package com.mohanpednekar.puzzlemechanics.jigsaw;

import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Objects;
import java.util.Queue;
import java.util.concurrent.Executor;

/**
 * Serializes engine intents and their delivery on independently injected
 * executors. A candidate is not committed to the controller until its
 * delivery transaction (including the consumer's persistence callback) succeeds.
 * The next intent reads that committed state, never a stale enqueue-time pose.
 * Ephemeral selections never emit durable changes.
 */
public final class PictureJigsawController {
    public interface Listener {
        void onSceneUpdated(PictureJigsawScene scene, boolean allowsRotation);
        /** Commit this exact immutable candidate synchronously, or throw on failure. */
        void onDurablePlacementsChanged(PictureJigsawIdentity identity,
                                        List<PictureJigsawPlacement> acceptedPlacements,
                                        boolean solved);
        void onPlacementRejected(String errorCode);
        void onError(String message);
    }

    /** Opaque one-use confirmation of the exact identity, history and attachment. */
    public static final class RestartTicket {
        private final PictureJigsawController owner;
        private final PictureJigsawIdentity identity;
        private final long revision, attachment;
        private boolean used;
        private RestartTicket(PictureJigsawController owner, PictureJigsawIdentity identity,
                              long revision, long attachment) {
            this.owner = owner; this.identity = identity;
            this.revision = revision; this.attachment = attachment;
        }
    }
    private interface Work { Outcome run(State state); }
    private static final class State {
        final PictureJigsawIdentity identity;
        final List<PictureJigsawPlacement> placements;
        final PictureJigsawScene scene;
        final long revision;
        State(PictureJigsawIdentity identity, List<PictureJigsawPlacement> placements,
              PictureJigsawScene scene, long revision) {
            this.identity=identity; this.placements=placements; this.scene=scene; this.revision=revision;
        }
    }
    private static final class Outcome {
        final PictureJigsawWireResult.BoardState board;
        final PictureJigsawScene scene;
        final boolean persist, rejected;
        final String error;
        Outcome(PictureJigsawWireResult.BoardState board, PictureJigsawScene scene,
                boolean persist, boolean rejected, String error) {
            this.board=board; this.scene=scene; this.persist=persist; this.rejected=rejected; this.error=error;
        }
        static Outcome error(String error, boolean rejected) {
            return new Outcome(null,null,false,rejected,error);
        }
    }
    private static final class Command {
        final long attachment;
        final boolean replacement;
        final Work work;
        Command(long attachment, boolean replacement, Work work) {
            this.attachment=attachment; this.replacement=replacement; this.work=work;
        }
    }

    private final PictureJigsawClient client;
    private final Executor workerExecutor, deliveryExecutor;
    private final Object stateLock = new Object();
    private final Queue<Command> commands = new ArrayDeque<Command>();
    private boolean running;
    private int pendingReplacements;
    private long attachment, revision;
    private PictureJigsawIdentity identity;
    private boolean allowsRotation;
    private List<PictureJigsawPlacement> durablePlacements = Collections.emptyList();
    private PictureJigsawScene currentScene;
    private Listener listener;

    public PictureJigsawController(PictureJigsawClient client, Executor workerExecutor,
                                   Executor deliveryExecutor) {
        this.client=Objects.requireNonNull(client,"client");
        this.workerExecutor=Objects.requireNonNull(workerExecutor,"workerExecutor");
        this.deliveryExecutor=Objects.requireNonNull(deliveryExecutor,"deliveryExecutor");
    }
    public void setListener(Listener next) {
        synchronized(stateLock) {
            if(listener!=next){listener=next; attachment++;}
        }
    }
    /** Detach an exact listener without removing a newer attachment. */
    public void detachListener(Listener expected) {
        synchronized(stateLock) {
            if(listener==expected&&listener!=null){listener=null; attachment++;}
        }
    }
    public PictureJigsawIdentity getIdentity(){synchronized(stateLock){return identity;}}
    public List<PictureJigsawPlacement> getDurablePlacements(){synchronized(stateLock){return durablePlacements;}}
    public PictureJigsawSelection getSelection(){synchronized(stateLock){return currentScene==null?null:currentScene.getSelection();}}
    public PictureJigsawScene getCurrentScene(){synchronized(stateLock){return currentScene;}}
    public boolean allowsRotation(){synchronized(stateLock){return allowsRotation;}}
    public boolean isReplacementPending(){synchronized(stateLock){return pendingReplacements>0;}}

    public void generate(final PictureJigsawIdentity nextIdentity) {
        Objects.requireNonNull(nextIdentity,"nextIdentity");
        enqueue(true, state -> boardOutcome(client.generate(nextIdentity),true,false));
    }
    public void open(final PictureJigsawIdentity nextIdentity, final List<PictureJigsawPlacement> savedPlacements) {
        Objects.requireNonNull(nextIdentity,"nextIdentity");
        final List<PictureJigsawPlacement> snapshot=Collections.unmodifiableList(
                new ArrayList<PictureJigsawPlacement>(Objects.requireNonNull(savedPlacements,"savedPlacements")));
        enqueue(true, state -> boardOutcome(client.open(nextIdentity,snapshot),false,false));
    }

    public void selectPiece(final int pieceID) {
        enqueue(false, state -> {
            if(!playable(state)||state.scene.findTrayDrawing(pieceID)==null)return null;
            PictureJigsawSelection prev=state.scene.getSelection();
            return selectionOutcome(state,prev!=null&&prev.getPieceID()==pieceID
                    ?null:new PictureJigsawSelection(pieceID,0));
        });
    }
    public void clearSelection() {
        enqueue(false,state -> !playable(state)||state.scene.getSelection()==null?null:selectionOutcome(state,null));
    }
    public void rotateSelectedClockwise() {
        enqueue(false,state -> {
            if(!playable(state)||!state.scene.canRotate())return null;
            PictureJigsawSelection selected=state.scene.getSelection();
            if(selected==null)return null;
            return selectionOutcome(state,new PictureJigsawSelection(selected.getPieceID(),
                    (selected.getQuarterTurns()+1)%4));
        });
    }
    public void placeSelectedAtCell(final int cell) {
        enqueue(false,state -> {
            if(!playable(state)||state.scene.getSelection()==null)return null;
            PictureJigsawSelection sel=state.scene.getSelection();
            return placeOutcome(state,new PictureJigsawPlacement(sel.getPieceID(),cell,sel.getQuarterTurns()));
        });
    }
    /** A drag uses the latest committed orientation at execution, not an old UI pose. */
    public void dropPieceAtCell(final int pieceID, final int cell) {
        enqueue(false,state -> {
            if(!playable(state))return null;
            PictureJigsawSelection sel=state.scene.getSelection();
            int turns=sel!=null&&sel.getPieceID()==pieceID?sel.getQuarterTurns():0;
            return placeOutcome(state,new PictureJigsawPlacement(pieceID,cell,turns));
        });
    }
    public void placePieceAtCell(final int pieceID, final int cell, final int quarterTurns) {
        final PictureJigsawPlacement proposal=new PictureJigsawPlacement(pieceID,cell,quarterTurns);
        enqueue(false,state -> playable(state)?placeOutcome(state,proposal):null);
    }
    public void undo() {
        enqueue(false,state -> playable(state)&&state.scene.canUndo()
                ?boardOutcome(client.undo(state.identity,state.placements),true,false):null);
    }

    public RestartTicket captureRestartTicket() {
        synchronized(stateLock) {
            // No dialog should promise to replace progress that is still changing.
            return identity==null||running||pendingReplacements>0?null:
                    new RestartTicket(this,identity,revision,attachment);
        }
    }
    public void restart(boolean confirmed) {
        if(confirmed)restart(captureRestartTicket(),true);
    }
    public void restart(RestartTicket ticket, boolean confirmed) {
        if(ticket==null)return;
        if(!confirmed){synchronized(stateLock){if(ticket.owner==this)ticket.used=true;}return;}
        boolean launch;
        synchronized(stateLock) {
            if(ticket.owner!=this||ticket.used||ticket.attachment!=attachment||ticket.revision!=revision
                    ||!Objects.equals(ticket.identity,identity)||running||pendingReplacements>0)return;
            ticket.used=true;
            // Reserve the replacement intent before releasing the lock.
            commands.add(new Command(attachment,true,state ->
                    ticket.revision==state.revision&&ticket.identity.equals(state.identity)
                            ?boardOutcome(client.restart(state.identity,state.placements),true,false):null));
            pendingReplacements++;
            running=true;
            launch=true;
        }
        if(launch)runNext();
    }
    private static boolean playable(State state) {
        return state.identity!=null&&state.scene!=null&&!state.scene.isSolved();
    }
    private Outcome placeOutcome(State state,PictureJigsawPlacement proposal) {
        return boardOutcome(client.place(state.identity,state.placements,proposal),true,true);
    }
    private Outcome boardOutcome(PictureJigsawWireResult<PictureJigsawWireResult.BoardState> response,
                                 boolean persist,boolean rejected) {
        if(!response.isOk())return Outcome.error(response.getError(),rejected);
        PictureJigsawWireResult.BoardState board=response.getValue();
        PictureJigsawWireResult<PictureJigsawScene> next=client.presentation(board.getIdentity(),board.getPlacements(),null);
        if(!next.isOk())return Outcome.error(next.getError(),false);
        if(board.isSolved()!=next.getValue().isSolved()||board.canUndo()!=next.getValue().canUndo())
            return Outcome.error("Board outcome does not match projection",false);
        return new Outcome(board,next.getValue(),persist,false,null);
    }
    private Outcome selectionOutcome(State state,PictureJigsawSelection next) {
        PictureJigsawWireResult<PictureJigsawScene> response=client.presentation(state.identity,state.placements,next);
        return response.isOk()?new Outcome(null,response.getValue(),false,false,null):Outcome.error(response.getError(),false);
    }
    private void enqueue(boolean replacement,Work work) {
        boolean launch=false;
        synchronized(stateLock) {
            // Stale input from the visible old puzzle cannot act on a pending identity replacement.
            if(!replacement&&pendingReplacements>0)return;
            commands.add(new Command(attachment,replacement,work));
            if(replacement)pendingReplacements++;
            if(!running){running=true;launch=true;}
        }
        if(launch)runNext();
    }
    private void runNext() {
        final Command command;
        synchronized(stateLock) {
            command=commands.peek();
            if(command==null){running=false;return;}
        }
        workerExecutor.execute(() -> {
            final State state;
            synchronized(stateLock) {
                state=command.attachment==attachment?new State(identity,durablePlacements,currentScene,revision):null;
            }
            Outcome outcome=null;
            if(state!=null) {
                try {outcome=command.work.run(state);}
                catch(RuntimeException e){outcome=Outcome.error(safeMessage(e),false);}
            }
            final Outcome result=outcome;
            deliveryExecutor.execute(() -> finish(command,result));
        });
    }
    private void finish(Command command,Outcome outcome) {
        try {
            synchronized(stateLock) {
                // Listener reassignment before delivery discards an uncommitted
                // candidate. A committed mutation has already delivered its
                // one persistence callback, never dropped by a newer intent.
                if(command.attachment!=attachment||outcome==null)return;
                Listener active=listener;
                if(outcome.error!=null) {
                    if(active!=null){
                        if(outcome.rejected)active.onPlacementRejected(outcome.error);
                        else active.onError(outcome.error);
                    }
                    return;
                }
                if(outcome.board!=null) {
                    if(outcome.persist&&active!=null) {
                        try {active.onDurablePlacementsChanged(outcome.board.getIdentity(),
                                outcome.board.getPlacements(),outcome.board.isSolved());}
                        catch(RuntimeException e){if(command.attachment==attachment)active.onError(safeMessage(e));return;}
                    }
                    identity=outcome.board.getIdentity();
                    durablePlacements=outcome.board.getPlacements();
                    allowsRotation=outcome.board.allowsRotation();
                    revision++;
                }
                currentScene=outcome.scene;
                // A reentrant persistence listener could detach itself.
                if(active!=null&&command.attachment==attachment)active.onSceneUpdated(currentScene,allowsRotation);
            }
        } finally {
            synchronized(stateLock) {
                commands.remove();
                if(command.replacement)pendingReplacements--;
            }
            runNext();
        }
    }
    private static String safeMessage(RuntimeException e) {
        String message=e.getMessage();
        return message==null||message.isEmpty()?e.getClass().getSimpleName():message;
    }
}
