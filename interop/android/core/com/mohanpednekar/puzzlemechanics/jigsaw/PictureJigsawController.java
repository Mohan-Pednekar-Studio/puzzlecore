package com.mohanpednekar.puzzlemechanics.jigsaw;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Objects;
import java.util.concurrent.Executor;

/**
 * UI-neutral controller coordinating the authoritative {@link PictureJigsawClient}
 * with a native presentation view. Engine work runs on the injected worker
 * {@link Executor}; callbacks fire on the injected delivery {@link Executor}.
 * Stale out-of-order responses are discarded using a monotonic request token.
 *
 * <p>Only accepted durable {@code placements} are emitted to
 * {@link Listener#onDurablePlacementsChanged(PictureJigsawIdentity, List, boolean)}.
 * Ephemeral tray selection and rotation never alter saved history.
 */
public final class PictureJigsawController {
    public interface Listener {
        void onSceneUpdated(PictureJigsawScene scene, boolean allowsRotation);
        void onDurablePlacementsChanged(PictureJigsawIdentity identity,
                                        List<PictureJigsawPlacement> acceptedPlacements,
                                        boolean solved);
        void onPlacementRejected(String errorCode);
        void onError(String message);
    }

    private final PictureJigsawClient client;
    private final Executor workerExecutor;
    private final Executor deliveryExecutor;

    private final Object stateLock = new Object();
    private long requestSequence;
    private PictureJigsawIdentity identity;
    private boolean allowsRotation;
    private List<PictureJigsawPlacement> durablePlacements = Collections.emptyList();
    private PictureJigsawSelection selection;
    private PictureJigsawScene currentScene;
    private Listener listener;

    public PictureJigsawController(PictureJigsawClient client,
                                   Executor workerExecutor,
                                   Executor deliveryExecutor) {
        this.client = Objects.requireNonNull(client, "client");
        this.workerExecutor = Objects.requireNonNull(workerExecutor, "workerExecutor");
        this.deliveryExecutor = Objects.requireNonNull(deliveryExecutor, "deliveryExecutor");
    }

    public void setListener(Listener listener) {
        synchronized (stateLock) {
            this.listener = listener;
        }
    }

    public PictureJigsawIdentity getIdentity() {
        synchronized (stateLock) {
            return identity;
        }
    }

    public List<PictureJigsawPlacement> getDurablePlacements() {
        synchronized (stateLock) {
            return durablePlacements;
        }
    }

    public PictureJigsawSelection getSelection() {
        synchronized (stateLock) {
            return selection;
        }
    }

    public PictureJigsawScene getCurrentScene() {
        synchronized (stateLock) {
            return currentScene;
        }
    }

    public boolean allowsRotation() {
        synchronized (stateLock) {
            return allowsRotation;
        }
    }

    public void generate(final PictureJigsawIdentity nextIdentity) {
        Objects.requireNonNull(nextIdentity, "nextIdentity");
        final long token = nextToken();
        workerExecutor.execute(new Runnable() {
            @Override
            public void run() {
                try {
                    PictureJigsawWireResult<PictureJigsawWireResult.BoardState> boardResult =
                            client.generate(nextIdentity);
                    if (!boardResult.isOk()) {
                        deliverError(token, boardResult.getError());
                        return;
                    }
                    PictureJigsawWireResult.BoardState board = boardResult.getValue();
                    PictureJigsawWireResult<PictureJigsawScene> sceneResult =
                            client.presentation(nextIdentity, board.getPlacements(), null);
                    if (!sceneResult.isOk()) {
                        deliverError(token, sceneResult.getError());
                        return;
                    }
                    commitBoardAndScene(token, board, sceneResult.getValue(), null, true);
                } catch (RuntimeException e) {
                    deliverError(token, safeMessage(e));
                }
            }
        });
    }

    public void open(final PictureJigsawIdentity nextIdentity,
                     final List<PictureJigsawPlacement> savedPlacements) {
        Objects.requireNonNull(nextIdentity, "nextIdentity");
        final List<PictureJigsawPlacement> snapshot =
                Collections.unmodifiableList(new ArrayList<PictureJigsawPlacement>(
                        Objects.requireNonNull(savedPlacements, "savedPlacements")));
        final long token = nextToken();
        workerExecutor.execute(new Runnable() {
            @Override
            public void run() {
                try {
                    PictureJigsawWireResult<PictureJigsawWireResult.BoardState> boardResult =
                            client.open(nextIdentity, snapshot);
                    if (!boardResult.isOk()) {
                        deliverError(token, boardResult.getError());
                        return;
                    }
                    PictureJigsawWireResult.BoardState board = boardResult.getValue();
                    PictureJigsawWireResult<PictureJigsawScene> sceneResult =
                            client.presentation(nextIdentity, board.getPlacements(), null);
                    if (!sceneResult.isOk()) {
                        deliverError(token, sceneResult.getError());
                        return;
                    }
                    commitBoardAndScene(token, board, sceneResult.getValue(), null, false);
                } catch (RuntimeException e) {
                    deliverError(token, safeMessage(e));
                }
            }
        });
    }

    /** Selects an unplaced tray piece with ephemeral zero relative rotation. */
    public void selectPiece(final int pieceID) {
        final PictureJigsawIdentity id;
        final List<PictureJigsawPlacement> placements;
        final PictureJigsawScene scene;
        synchronized (stateLock) {
            id = identity;
            placements = durablePlacements;
            scene = currentScene;
        }
        if (id == null || scene == null || scene.isSolved()) {
            return;
        }
        if (scene.findTrayDrawing(pieceID) == null) {
            return;
        }
        if (selectionMatches(pieceID)) {
            clearSelection();
            return;
        }
        requestSelection(id, placements, new PictureJigsawSelection(pieceID, 0));
    }

    public void clearSelection() {
        final PictureJigsawIdentity id;
        final List<PictureJigsawPlacement> placements;
        final PictureJigsawScene scene;
        synchronized (stateLock) {
            id = identity;
            placements = durablePlacements;
            scene = currentScene;
            if (selection == null) {
                return;
            }
        }
        if (id == null || scene == null) {
            return;
        }
        requestSelection(id, placements, null);
    }

    /** Rotates the currently selected tray piece 90 degrees clockwise when allowed. */
    public void rotateSelectedClockwise() {
        final PictureJigsawIdentity id;
        final List<PictureJigsawPlacement> placements;
        final PictureJigsawScene scene;
        final PictureJigsawSelection currentSelection;
        synchronized (stateLock) {
            id = identity;
            placements = durablePlacements;
            scene = currentScene;
            currentSelection = selection;
        }
        if (id == null || scene == null || currentSelection == null || !scene.canRotate()) {
            return;
        }
        PictureJigsawSelection rotated = new PictureJigsawSelection(
                currentSelection.getPieceID(),
                (currentSelection.getQuarterTurns() + 1) % 4);
        requestSelection(id, placements, rotated);
    }

    /** Submits the currently selected piece and relative turns to the engine for validation. */
    public void placeSelectedAtCell(int cell) {
        final PictureJigsawSelection currentSelection;
        synchronized (stateLock) {
            currentSelection = selection;
        }
        if (currentSelection == null) {
            return;
        }
        placePieceAtCell(currentSelection.getPieceID(), cell, currentSelection.getQuarterTurns());
    }

    /** Submits a candidate placement to the engine; never mutates state on rejection. */
    public void placePieceAtCell(final int pieceID, final int cell, final int quarterTurns) {
        final PictureJigsawIdentity id;
        final List<PictureJigsawPlacement> placements;
        final PictureJigsawScene scene;
        synchronized (stateLock) {
            id = identity;
            placements = durablePlacements;
            scene = currentScene;
        }
        if (id == null || scene == null || scene.isSolved()) {
            return;
        }
        final PictureJigsawPlacement proposal = new PictureJigsawPlacement(pieceID, cell, quarterTurns);
        final long token = nextToken();
        workerExecutor.execute(new Runnable() {
            @Override
            public void run() {
                try {
                    PictureJigsawWireResult<PictureJigsawWireResult.BoardState> result =
                            client.place(id, placements, proposal);
                    if (!result.isOk()) {
                        deliverRejection(token, result.getError());
                        return;
                    }
                    PictureJigsawWireResult.BoardState board = result.getValue();
                    PictureJigsawWireResult<PictureJigsawScene> sceneResult =
                            client.presentation(id, board.getPlacements(), null);
                    if (!sceneResult.isOk()) {
                        deliverError(token, sceneResult.getError());
                        return;
                    }
                    commitBoardAndScene(token, board, sceneResult.getValue(), null, true);
                } catch (RuntimeException e) {
                    deliverError(token, safeMessage(e));
                }
            }
        });
    }

    public void undo() {
        final PictureJigsawIdentity id;
        final List<PictureJigsawPlacement> placements;
        final PictureJigsawScene scene;
        synchronized (stateLock) {
            id = identity;
            placements = durablePlacements;
            scene = currentScene;
        }
        if (id == null || scene == null || !scene.canUndo()) {
            return;
        }
        final long token = nextToken();
        workerExecutor.execute(new Runnable() {
            @Override
            public void run() {
                try {
                    PictureJigsawWireResult<PictureJigsawWireResult.BoardState> result =
                            client.undo(id, placements);
                    if (!result.isOk()) {
                        deliverError(token, result.getError());
                        return;
                    }
                    PictureJigsawWireResult.BoardState board = result.getValue();
                    PictureJigsawWireResult<PictureJigsawScene> sceneResult =
                            client.presentation(id, board.getPlacements(), null);
                    if (!sceneResult.isOk()) {
                        deliverError(token, sceneResult.getError());
                        return;
                    }
                    commitBoardAndScene(token, board, sceneResult.getValue(), null, true);
                } catch (RuntimeException e) {
                    deliverError(token, safeMessage(e));
                }
            }
        });
    }

    /**
     * Restarts the active puzzle only when the consumer has explicitly confirmed
     * replacing the durable progress.
     */
    public void restart(boolean confirmed) {
        if (!confirmed) {
            return;
        }
        final PictureJigsawIdentity id;
        final List<PictureJigsawPlacement> placements;
        synchronized (stateLock) {
            id = identity;
            placements = durablePlacements;
        }
        if (id == null) {
            return;
        }
        final long token = nextToken();
        workerExecutor.execute(new Runnable() {
            @Override
            public void run() {
                try {
                    PictureJigsawWireResult<PictureJigsawWireResult.BoardState> result =
                            client.restart(id, placements);
                    if (!result.isOk()) {
                        deliverError(token, result.getError());
                        return;
                    }
                    PictureJigsawWireResult.BoardState board = result.getValue();
                    PictureJigsawWireResult<PictureJigsawScene> sceneResult =
                            client.presentation(id, board.getPlacements(), null);
                    if (!sceneResult.isOk()) {
                        deliverError(token, sceneResult.getError());
                        return;
                    }
                    commitBoardAndScene(token, board, sceneResult.getValue(), null, true);
                } catch (RuntimeException e) {
                    deliverError(token, safeMessage(e));
                }
            }
        });
    }

    private void requestSelection(final PictureJigsawIdentity id,
                                  final List<PictureJigsawPlacement> placements,
                                  final PictureJigsawSelection nextSelection) {
        final long token = nextToken();
        workerExecutor.execute(new Runnable() {
            @Override
            public void run() {
                try {
                    PictureJigsawWireResult<PictureJigsawScene> sceneResult =
                            client.presentation(id, placements, nextSelection);
                    if (!sceneResult.isOk()) {
                        deliverError(token, sceneResult.getError());
                        return;
                    }
                    final PictureJigsawScene scene = sceneResult.getValue();
                    final Listener activeListener;
                    final boolean rotationAllowed;
                    synchronized (stateLock) {
                        if (token != requestSequence) {
                            return;
                        }
                        selection = nextSelection;
                        currentScene = scene;
                        rotationAllowed = allowsRotation;
                        activeListener = listener;
                    }
                    if (activeListener != null) {
                        deliveryExecutor.execute(new Runnable() {
                            @Override
                            public void run() {
                                if (isCurrent(token)) {
                                    activeListener.onSceneUpdated(scene, rotationAllowed);
                                }
                            }
                        });
                    }
                } catch (RuntimeException e) {
                    deliverError(token, safeMessage(e));
                }
            }
        });
    }

    private void commitBoardAndScene(final long token,
                                     final PictureJigsawWireResult.BoardState board,
                                     final PictureJigsawScene scene,
                                     final PictureJigsawSelection nextSelection,
                                     final boolean notifyPersistence) {
        final Listener activeListener;
        synchronized (stateLock) {
            if (token != requestSequence) {
                return;
            }
            identity = board.getIdentity();
            allowsRotation = board.allowsRotation();
            durablePlacements = board.getPlacements();
            selection = nextSelection;
            currentScene = scene;
            activeListener = listener;
        }
        if (activeListener != null) {
            deliveryExecutor.execute(new Runnable() {
                @Override
                public void run() {
                    if (!isCurrent(token)) {
                        return;
                    }
                    if (notifyPersistence) {
                        activeListener.onDurablePlacementsChanged(
                                board.getIdentity(), board.getPlacements(), board.isSolved());
                    }
                    activeListener.onSceneUpdated(scene, board.allowsRotation());
                }
            });
        }
    }

    private void deliverRejection(final long token, final String errorCode) {
        final Listener activeListener;
        synchronized (stateLock) {
            if (token != requestSequence) {
                return;
            }
            activeListener = listener;
        }
        if (activeListener != null) {
            deliveryExecutor.execute(new Runnable() {
                @Override
                public void run() {
                    if (isCurrent(token)) {
                        activeListener.onPlacementRejected(errorCode);
                    }
                }
            });
        }
    }

    private void deliverError(final long token, final String message) {
        final Listener activeListener;
        synchronized (stateLock) {
            if (token != requestSequence) {
                return;
            }
            activeListener = listener;
        }
        if (activeListener != null) {
            deliveryExecutor.execute(new Runnable() {
                @Override
                public void run() {
                    if (isCurrent(token)) {
                        activeListener.onError(message);
                    }
                }
            });
        }
    }

    private long nextToken() {
        synchronized (stateLock) {
            requestSequence++;
            return requestSequence;
        }
    }

    private boolean isCurrent(long token) {
        synchronized (stateLock) {
            return token == requestSequence;
        }
    }

    private boolean selectionMatches(int pieceID) {
        synchronized (stateLock) {
            return selection != null && selection.getPieceID() == pieceID;
        }
    }

    private static String safeMessage(RuntimeException e) {
        String message = e.getMessage();
        return (message == null || message.isEmpty()) ? e.getClass().getSimpleName() : message;
    }
}
