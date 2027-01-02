package com.mohanpednekar.puzzlemechanics.jigsaw;

import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Map;

/** Actual JVM -> existing JNI -> Swift engine proof. No synthetic engine response. */
public final class PictureJigsawNativeWitness {
    private static int checks;
    private static void check(boolean condition,String label){
        checks++;
        if(!condition)throw new AssertionError(label);
    }
    private static Map<String,Object> raw(JigsawTransport nativeWire,String operation,PictureJigsawIdentity id,String extra){
        String request="{\"family\":\"pictureJigsaw\",\"schemaVersion\":1,\"operation\":\""+operation+
                "\",\"recipeVersion\":1,\"difficulty\":\""+id.getDifficulty()+"\",\"seed\":\""+id.getSeed()+"\""+extra+"}";
        return JigsawJson.asObject(JigsawJson.parse(nativeWire.handle(request.getBytes(StandardCharsets.UTF_8)),65536),"real wire");
    }
    private static void runLevel(String difficulty,String seed){
        JigsawTransport nativeWire=JigsawTransport.nativeTransport();
        PictureJigsawClient client=new PictureJigsawClient(nativeWire);
        PictureJigsawIdentity id=new PictureJigsawIdentity(1,difficulty,seed);
        Map<String,Object> generated=raw(nativeWire,"generate",id,"");
        PictureJigsawWireResult.BoardState initial=client.generate(id).getValue();
        int units=initial.getUnitsPerCell(), columns=initial.getColumns();
        List<Object> pieces=JigsawJson.requireArray(generated,"pieces");
        check(pieces.size()==initial.getRows()*columns,"real generated geometry");
        Map<String,Object> projection=JigsawJson.requireObject(raw(nativeWire,"presentation",id,",\"placements\":[],\"selection\":null"),"presentation");
        check(!projection.containsKey("selection"),"Swift nil selection is omitted");
        for(Object piece:JigsawJson.requireArray(projection,"tray"))
            check(!JigsawJson.asObject(piece,"drawing").containsKey("cell"),"Swift nil tray cell is omitted");
        List<PictureJigsawPlacement> history=new ArrayList<PictureJigsawPlacement>();
        final List<List<PictureJigsawPlacement>> durable=new ArrayList<List<PictureJigsawPlacement>>();
        PictureJigsawController controller=new PictureJigsawController(client,Runnable::run,Runnable::run);
        controller.setListener(new PictureJigsawController.Listener(){
            @Override public void onSceneUpdated(PictureJigsawScene scene,boolean rotation){}
            @Override public void onDurablePlacementsChanged(PictureJigsawIdentity actual,List<PictureJigsawPlacement> accepted,boolean solved){
                check(id.equals(actual),"exact identity");durable.add(accepted);
            }
            @Override public void onPlacementRejected(String errorCode){check("moveUnavailable".equals(errorCode),"real rejection");}
            @Override public void onError(String error){throw new AssertionError(error);}
        });
        controller.generate(id);
        check(controller.getCurrentScene().getSelection()==null&&controller.getCurrentScene().getTray().size()==pieces.size(),"real generate + presentation");
        for(Object value:pieces){
            // Public source-picture metadata supplies a known correct witness;
            // this mapping is test-only, never used by the adapter.
            Map<String,Object> piece=JigsawJson.asObject(value,"piece");
            int pieceID=JigsawJson.requireInt(piece,"id");
            int turns=(4-JigsawJson.requireInt(piece,"initialQuarterTurns"))%4;
            Map<String,Object> origin=JigsawJson.requireObject(piece,"imageOrigin");
            int cell=JigsawJson.requireInt(origin,"y")/units*columns+JigsawJson.requireInt(origin,"x")/units;
            controller.selectPiece(pieceID);
            check(controller.getSelection().equals(new PictureJigsawSelection(pieceID,0)),"real selection");
            if(initial.allowsRotation()){
                for(int i=0;i<4;i++){
                    controller.rotateSelectedClockwise();
                    check(controller.getSelection().getQuarterTurns()==(i+1)%4,"real four rotation cycle");
                }
            }
            for(int i=0;i<turns;i++)controller.rotateSelectedClockwise();
            int wrong=(cell+1)%(pieces.size());
            controller.placeSelectedAtCell(wrong);
            check(controller.getDurablePlacements().equals(history),"wrong drop preserves real history");
            controller.placeSelectedAtCell(cell);
            history.add(new PictureJigsawPlacement(pieceID,cell,turns));
            check(controller.getDurablePlacements().equals(history)&&controller.getCurrentScene().getSelection()==null,"real accepted placement");
            check(client.open(id,history).getValue().getPlacements().equals(history),"real restore");
        }
        check(controller.getCurrentScene().isSolved()&&durable.size()==1+pieces.size(),"real terminal and one write per accepted placement");
        // Resume an incomplete real history, undo and restart with exact identity.
        controller.open(id,Collections.singletonList(history.get(0)));
        controller.undo();
        check(controller.getDurablePlacements().isEmpty()&&!controller.getCurrentScene().isSolved(),"real incomplete undo");
        controller.open(id,Collections.singletonList(history.get(0)));
        controller.restart(controller.captureRestartTicket(),true);
        check(controller.getDurablePlacements().isEmpty(),"real confirmed restart");
    }
    public static void main(String[] args) {
        runLevel("beginner","1");
        runLevel("easy","18446744073709551615");
        System.out.println("PictureJigsawNativeWitness: "+checks+" real JNI/Swift checks passed.");
    }
}
