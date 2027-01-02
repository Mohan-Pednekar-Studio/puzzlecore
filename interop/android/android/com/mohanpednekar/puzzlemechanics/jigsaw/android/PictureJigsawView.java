package com.mohanpednekar.puzzlemechanics.jigsaw.android;

import android.content.Context;
import android.util.DisplayMetrics;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.Button;
import android.widget.HorizontalScrollView;
import android.widget.LinearLayout;
import android.widget.TextView;

import com.mohanpednekar.puzzlemechanics.jigsaw.JigsawLabels;
import com.mohanpednekar.puzzlemechanics.jigsaw.PictureJigsawController;
import com.mohanpednekar.puzzlemechanics.jigsaw.PictureJigsawIdentity;
import com.mohanpednekar.puzzlemechanics.jigsaw.PictureJigsawPlacement;
import com.mohanpednekar.puzzlemechanics.jigsaw.PictureJigsawScene;
import com.mohanpednekar.puzzlemechanics.jigsaw.PictureJigsawSelection;

import java.util.List;
import java.util.Objects;

/**
 * Neutral reusable Android picture-jigsaw view combining the authoritative
 * {@link JigsawBoardView}, accessible Rotate / Undo / Restart controls, a live
 * status readout, and a horizontally scrollable tray of {@link JigsawPieceView}
 * tiles. Consumers inject {@link PictureJigsawController}, imagery, localized
 * labels, styling, and explicit restart confirmation.
 */
public final class PictureJigsawView extends LinearLayout {
    public interface RestartConfirmationHandler {
        /**
         * Displays consumer-owned confirmation UI and invokes {@code confirm.run()}
         * only when the player explicitly confirms replacing current progress.
         */
        void requestRestartConfirmation(Runnable confirm);
    }

    public interface PersistenceHandler {
        void onDurablePlacementsChanged(PictureJigsawIdentity identity,
                                        List<PictureJigsawPlacement> acceptedPlacements,
                                        boolean solved);
        void onError(String message);
    }

    private final JigsawBoardView boardView;
    private final TextView statusView;
    private final Button rotateButton;
    private final Button undoButton;
    private final Button restartButton;
    private final LinearLayout trayContainer;

    private PictureJigsawController controller;
    private PictureJigsawController.Listener attachedListener;
    private long attachmentGeneration;
    private JigsawImageProvider imageProvider;
    private JigsawLabels labels = new JigsawLabels.Defaults();
    private JigsawStyle style = JigsawStyle.neutralDefaults();
    private RestartConfirmationHandler restartConfirmationHandler;
    private PersistenceHandler persistenceHandler;
    private boolean lastAllowsRotation;
    private PictureJigsawIdentity lastRenderedIdentity;

    public PictureJigsawView(Context context) {
        super(context);
        setOrientation(VERTICAL);

        float density = density();
        int minTouchPx = Math.round(48f * density);

        boardView = new JigsawBoardView(context);
        LayoutParams boardParams = new LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f);
        addView(boardView, boardParams);

        statusView = new TextView(context);
        statusView.setAccessibilityLiveRegion(ACCESSIBILITY_LIVE_REGION_POLITE);
        statusView.setGravity(Gravity.CENTER);
        int statusPad = Math.round(6f * density);
        statusView.setPadding(statusPad, statusPad, statusPad, statusPad);
        addView(statusView, new LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));

        LinearLayout controlsRow = new LinearLayout(context);
        controlsRow.setOrientation(HORIZONTAL);
        controlsRow.setGravity(Gravity.CENTER);

        rotateButton = new Button(context);
        rotateButton.setMinimumHeight(minTouchPx);
        rotateButton.setMinimumWidth(minTouchPx);
        rotateButton.setEnabled(false);

        undoButton = new Button(context);
        undoButton.setMinimumHeight(minTouchPx);
        undoButton.setMinimumWidth(minTouchPx);
        undoButton.setEnabled(false);

        restartButton = new Button(context);
        restartButton.setMinimumHeight(minTouchPx);
        restartButton.setMinimumWidth(minTouchPx);
        restartButton.setEnabled(false);

        LayoutParams buttonParams = new LayoutParams(
                0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f);
        controlsRow.addView(rotateButton, buttonParams);
        controlsRow.addView(undoButton, buttonParams);
        controlsRow.addView(restartButton, buttonParams);
        addView(controlsRow, new LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));

        HorizontalScrollView trayScroll = new HorizontalScrollView(context);
        trayScroll.setHorizontalScrollBarEnabled(true);
        trayContainer = new LinearLayout(context);
        trayContainer.setOrientation(HORIZONTAL);
        trayContainer.setGravity(Gravity.CENTER_VERTICAL);
        int trayPad = Math.round(8f * density);
        trayContainer.setPadding(trayPad, trayPad, trayPad, trayPad);
        trayScroll.addView(trayContainer, new ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        addView(trayScroll, new LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));

        applyLabels(labels);
        wireControls();
    }

    private void wireControls() {
        boardView.setCellListener(new JigsawBoardView.CellListener() {
            @Override
            public void onCellActivated(int cell) {
                if (controller != null) {
                    controller.placeSelectedAtCell(cell);
                }
            }

            @Override
            public void onPieceDroppedOnCell(int pieceID, int cell) {
                if (controller == null) {
                    return;
                }
                controller.dropPieceAtCell(pieceID, cell);
            }
        });

        rotateButton.setOnClickListener(new OnClickListener() {
            @Override
            public void onClick(View v) {
                if (controller != null) {
                    controller.rotateSelectedClockwise();
                }
            }
        });

        undoButton.setOnClickListener(new OnClickListener() {
            @Override
            public void onClick(View v) {
                if (controller != null) {
                    controller.undo();
                }
            }
        });

        restartButton.setOnClickListener(new OnClickListener() {
            @Override
            public void onClick(View v) {
                if (controller == null || restartConfirmationHandler == null) {
                    return;
                }
                final PictureJigsawController target = controller;
                final long generation = attachmentGeneration;
                final RestartConfirmationHandler confirmation = restartConfirmationHandler;
                final PictureJigsawController.RestartTicket ticket = target.captureRestartTicket();
                if (ticket == null) return;
                confirmation.requestRestartConfirmation(new Runnable() {
                    @Override
                    public void run() {
                        if (isAttachment(target, generation) && restartConfirmationHandler == confirmation) target.restart(ticket, true);
                    }
                });
            }
        });
    }

    private boolean isAttachment(PictureJigsawController expected, long generation) {
        return controller == expected && attachmentGeneration == generation;
    }

    public void detachController() {
        attachmentGeneration++;
        if (controller != null && attachedListener != null) controller.detachListener(attachedListener);
        controller = null;
        attachedListener = null;
        clearScene();
    }

    private void clearScene() {
        lastAllowsRotation = false;
        lastRenderedIdentity = null;
        boardView.setScene(null);
        boardView.setDragContext(null);
        rotateButton.setVisibility(GONE);
        rotateButton.setEnabled(false);
        undoButton.setEnabled(false);
        restartButton.setEnabled(false);
        statusView.setText("");
        trayContainer.removeAllViews();
    }

    public void attachController(PictureJigsawController nextController) {
        Objects.requireNonNull(nextController, "nextController");
        detachController();
        this.controller = nextController;
        final long generation = attachmentGeneration;
        final PictureJigsawController target = nextController;
        final PersistenceHandler persistence = persistenceHandler;
        attachedListener = new PictureJigsawController.Listener() {
            @Override
            public void onSceneUpdated(PictureJigsawScene scene, boolean allowsRotation) {
                if (!isAttachment(target, generation)) return;
                lastAllowsRotation = allowsRotation;
                renderScene(scene, allowsRotation);
            }

            @Override
            public void onDurablePlacementsChanged(PictureJigsawIdentity identity,
                                                   List<PictureJigsawPlacement> acceptedPlacements,
                                                   boolean solved) {
                if (!isAttachment(target, generation)) throw new IllegalStateException("Stale puzzle attachment");
                if (persistence == null || persistenceHandler != persistence) throw new IllegalStateException("Puzzle persistence unavailable");
                persistence.onDurablePlacementsChanged(identity, acceptedPlacements, solved);
            }

            @Override
            public void onPlacementRejected(String errorCode) {
                if (!isAttachment(target, generation)) return;
                // statusView uses ACCESSIBILITY_LIVE_REGION_POLITE so TalkBack announces the update.
                statusView.setText(labels.statusPlacementRejected(errorCode));
            }

            @Override
            public void onError(String message) {
                if (!isAttachment(target, generation)) return;
                statusView.setText(labels.statusError());
                if (persistence != null && persistenceHandler == persistence) {
                    persistence.onError(message);
                }
            }
        };
        nextController.setListener(attachedListener);
        PictureJigsawScene existing = nextController.getCurrentScene();
        if (existing != null) {
            lastAllowsRotation = nextController.allowsRotation();
            renderScene(existing, lastAllowsRotation);
        }
    }

    public void setImageProvider(JigsawImageProvider provider) {
        this.imageProvider = provider;
        boardView.setImageProvider(provider);
        if (controller != null && controller.getCurrentScene() != null) {
            renderScene(controller.getCurrentScene(), lastAllowsRotation);
        }
    }

    public void setLabels(JigsawLabels nextLabels) {
        this.labels = Objects.requireNonNull(nextLabels, "nextLabels");
        applyLabels(nextLabels);
        boardView.setLabels(nextLabels);
        if (controller != null && controller.getCurrentScene() != null) {
            renderScene(controller.getCurrentScene(), lastAllowsRotation);
        }
    }

    public void setStyle(JigsawStyle nextStyle) {
        this.style = Objects.requireNonNull(nextStyle, "nextStyle");
        boardView.setStyle(nextStyle);
        if (controller != null && controller.getCurrentScene() != null) {
            renderScene(controller.getCurrentScene(), lastAllowsRotation);
        }
    }

    public void setRestartConfirmationHandler(RestartConfirmationHandler handler) {
        this.restartConfirmationHandler = handler;
        restartButton.setEnabled(handler != null && controller != null && controller.getCurrentScene() != null);
    }

    public void setPersistenceHandler(PersistenceHandler handler) {
        if (this.persistenceHandler == handler) return;
        this.persistenceHandler = handler;
        // A candidate prepared for a previous consumer cannot write to a new one.
        if (controller != null) attachController(controller);
    }

    private void applyLabels(JigsawLabels l) {
        rotateButton.setText(l.rotateButton());
        undoButton.setText(l.undoButton());
        restartButton.setText(l.restartButton());
    }

    private void renderScene(PictureJigsawScene scene, boolean allowsRotation) {
        PictureJigsawIdentity identity = controller == null ? null : controller.getIdentity();
        if (!Objects.equals(lastRenderedIdentity, identity)) boardView.setScene(null);
        lastRenderedIdentity = identity;
        boardView.setScene(scene);
        final Object dragContext = new Object();
        boardView.setDragContext(dragContext);
        rotateButton.setVisibility(allowsRotation ? VISIBLE : GONE);
        rotateButton.setEnabled(scene.canRotate());
        undoButton.setEnabled(scene.canUndo());
        restartButton.setEnabled(restartConfirmationHandler != null);

        int total = scene.getRows() * scene.getColumns();
        PictureJigsawSelection selection = scene.getSelection();
        if (scene.isSolved()) {
            statusView.setText(labels.statusSolved(total));
        } else if (selection != null) {
            statusView.setText(labels.statusSelected(
                    selection.getPieceID(), selection.getQuarterTurns(), allowsRotation));
        } else {
            statusView.setText(labels.statusIdle(scene.getPlaced().size(), total));
        }

        trayContainer.removeAllViews();
        final PictureJigsawController target = controller;
        final long generation = attachmentGeneration;
        float density = density();
        int tileSize = Math.round(Math.max(48f, style.trayTileSizeDp) * density);
        int gap = Math.round(6f * density);
        List<PictureJigsawScene.Drawing> tray = scene.getTray();
        for (int i = 0; i < tray.size(); i++) {
            final PictureJigsawScene.Drawing drawing = tray.get(i);
            boolean selected = selection != null && selection.getPieceID() == drawing.getPieceID();
            JigsawPieceView pieceView = new JigsawPieceView(getContext());
            pieceView.bind(drawing, scene.getPictureWidth(), scene.getPictureHeight(),
                    selected, allowsRotation, imageProvider, labels, style);
            pieceView.setDragContext(dragContext);
            pieceView.setOnClickListener(new OnClickListener() {
                @Override
                public void onClick(View v) {
                    if (target != null && isAttachment(target, generation)) {
                        target.selectPiece(drawing.getPieceID());
                    }
                }
            });
            LayoutParams tileParams = new LayoutParams(tileSize, tileSize);
            tileParams.setMargins(gap, 0, gap, 0);
            trayContainer.addView(pieceView, tileParams);
        }
    }

    private float density() {
        DisplayMetrics dm = getResources().getDisplayMetrics();
        return dm != null ? dm.density : 1f;
    }

    public JigsawBoardView getBoardView() {
        return boardView;
    }
}
