package com.mohanpednekar.puzzlemechanics.clueloop;
import com.mohanpednekar.puzzlemechanics.PuzzleMechanicsNative;
import com.mohanpednekar.puzzlemechanics.jigsaw.JigsawJson;
import com.mohanpednekar.puzzlemechanics.clueloop.ClueLoopClient.Action;
import com.mohanpednekar.puzzlemechanics.clueloop.ClueLoopClient.Board;
import com.mohanpednekar.puzzlemechanics.clueloop.ClueLoopClient.Identity;
import com.mohanpednekar.puzzlemechanics.clueloop.ClueLoopClient.Record;
import com.mohanpednekar.puzzlemechanics.clueloop.ClueLoopController.Observation;
import java.nio.charset.StandardCharsets;
import java.util.*;

/** Actual host JNI witness, plus malformed transport and versioned-store failure boundaries. */
public final class ClueLoopNativeWitness {
 interface Work{void run()throws Exception;}
 static void check(boolean b,String label){if(!b)throw new AssertionError(label);}
 static void reject(Work w,String label)throws Exception{try{w.run();}catch(IllegalArgumentException|IllegalStateException e){return;}throw new AssertionError("Accepted "+label);}
 static final class Memory implements ClueLoopController.Store {
  Observation now=new Observation("0",null);int writes,rev;boolean conflict,uncertain;
  @Override public Observation read(){return now;}
  @Override public Observation compareAndSet(Observation expected,Record next){
   if(conflict){conflict=false;now=new Observation(Integer.toString(++rev),now.record);}
   if(!now.equals(expected))return null;
   writes++;now=new Observation(Integer.toString(++rev),next);
   if(uncertain){uncertain=false;throw new IllegalStateException("Uncertain commit");}
   return now;
  }
 }
 static byte[] bytes(String value){return value.getBytes(StandardCharsets.UTF_8);}
 static String raw(byte[] bytes){return new String(bytes,StandardCharsets.UTF_8);}
 static String replaceExact(String data,String old,String next){check(data.contains(old),"Missing actual fixture field: "+old);return data.replace(old,next);}
 public static void main(String[] args)throws Exception{
  ClueLoopClient client=new ClueLoopClient();client.checkCapabilities();
  StringBuilder a=new StringBuilder("[");
  for(int i=0;i<257;i++){if(i!=0)a.append(',');a.append('0');}a.append(']');
  reject(()->JigsawJson.parse(bytes(a.toString()),65536),"legacy 257-item array");
  check(((List<?>)JigsawJson.parse(bytes(a.toString()),65536,4096)).size()==257,"dedicated bounded parser");
  reject(()->JigsawJson.parse(bytes("[]"),65536,4097),"unbounded parser setting");
  reject(()->JigsawJson.parse(bytes("{\"a\":1,\"a\":2}"),65536,4096),"duplicate key");
  reject(()->new Identity("easy","18446744073709551616"),"UInt64 overflow");
  reject(()->new Identity("beginner","042"),"noncanonical seed");
  Board max=client.generate(new Identity("beginner","18446744073709551615"));
  check(max.record.history.isEmpty()&&max.samePuzzle(client.open(max.record)),"exact UInt64 replay");
  for(String band:Arrays.asList("beginner","easy")){
   Identity id=new Identity(band,"42");
   Memory store=new Memory();ClueLoopController controller=new ClueLoopController(client,store);
   check(controller.reload()==null,"genuine empty slot");
   Board start=controller.generate(id);
   check(start.vertices.size()==16&&start.edges.size()==24&&start.cells.size()==9&&start.clues.size()==9,"actual projection");
   check(start.samePuzzle(client.open(start.record)),"same native seed geometry");
   reject(()->controller.generate(id),"overwrite existing slot");
   try{start.record.history.add(new Action(0,1));throw new AssertionError("Mutable history");}catch(UnsupportedOperationException expected){/* expected */}
   final int edge=start.editableEdgeIDs.get(0);
   Board marked=controller.mark(start,new Action(edge,ClueLoopClient.DRAWN));
   check(marked.record.history.size()==1&&marked.marks.get(edge)==ClueLoopClient.DRAWN&&store.writes==2,"actual draw and commit");
   reject(()->controller.mark(marked,new Action(edge,ClueLoopClient.DRAWN)),"no-op native input");
   check(store.writes==2&&controller.snapshot()==marked,"rejected input no write");
   reject(()->controller.mark(start,new Action(edge,ClueLoopClient.EXCLUDED)),"stale displayed board");
   ClueLoopController reopened=new ClueLoopController(client,store);Board reloaded=reopened.reload();
   check(reloaded.record.equals(marked.record)&&reloaded.samePuzzle(marked)&&reloaded.marks.equals(marked.marks),"exact reopened accepted history");
   ClueLoopController.RestartTicket ticket=controller.captureRestartTicket(marked);
   Board changed=controller.mark(marked,new Action(edge,ClueLoopClient.EXCLUDED));
   reject(()->controller.restart(ticket,true),"stale confirmation");
   Board undone=controller.undo(changed);check(undone.record.equals(marked.record),"exact undo");
   ClueLoopController.RestartTicket cancelled=controller.captureRestartTicket(undone);
   int writes=store.writes;controller.restart(cancelled,false);check(store.writes==writes,"cancel no write");
   reject(()->controller.restart(cancelled,true),"reused ticket");
   ClueLoopController.RestartTicket restart=controller.captureRestartTicket(undone);
   Board reset=controller.restart(restart,true);check(reset.record.history.isEmpty()&&reset.marks.equals(start.marks),"confirmed restart exact initial");
   store.conflict=true;
   reject(()->controller.mark(reset,new Action(edge,ClueLoopClient.EXCLUDED)),"external CAS conflict");
   check(controller.needsReload()&&controller.snapshot()==reset,"no unconfirmed candidate displayed");
   Board recovered=controller.reload();store.uncertain=true;
   reject(()->controller.mark(recovered,new Action(edge,ClueLoopClient.EXCLUDED)),"uncertain write");
   check(controller.needsReload()&&controller.snapshot()==recovered,"uncertain commit not displayed");
   Board after=controller.reload();check(after.record.history.size()==1&&after.marks.get(edge)==ClueLoopClient.EXCLUDED,"recover actual committed record");
   // Direct contradiction witness uses actual visible clue and literal edges,
   // not an independent solver or answer. The engine alone reports the conflict.
   Board fresh=client.generate(id);
   Integer target=null;for(int i=0;i<9;i++){Integer clue=fresh.clues.get(i);if(clue!=null&&clue<4){int available=0;for(int side:fresh.cells.get(i))if(fresh.fixed.get(side)!=ClueLoopClient.EXCLUDED)available++;if(available>clue){target=i;break;}}}
   if(target!=null){
    Board b=fresh;for(int side:fresh.cells.get(target))if(fresh.fixed.get(side)==ClueLoopClient.UNSET)b=client.mark(b.record,new Action(side,ClueLoopClient.DRAWN));
    check(b.clueConflicts.contains(target),"actual direct clue contradiction");
   }else check("easy".equals(band),"known beginner contradiction");
   // Fixed public-clue deduction witnesses for these exact seed-42 boards.
   // Submit ordinary Draw actions; no solver or solution-bearing input exists here.
   Board play=controller.restart(controller.captureRestartTicket(after),true);
   int[] drawn="beginner".equals(band)?new int[]{1,6,8,9,11,17,18,20,23}:new int[]{1,2,4,6,7,9,10,11,13,15,18,20,23};
   for(int side:drawn)play=controller.mark(play,new Action(side,ClueLoopClient.DRAWN));
   check(play.solved&&play.canUndo&&play.editableEdgeIDs.isEmpty()&&play.clueConflicts.isEmpty()&&play.vertexConflicts.isEmpty(),"actual engine terminal projection");
   Board solved=play;int solvedWrites=store.writes;reject(()->controller.mark(solved,new Action(edge,ClueLoopClient.EXCLUDED)),"post-solve edit");
   check(store.writes==solvedWrites,"post-solve no write");
   Board terminalReload=controller.reload();check(terminalReload.solved&&terminalReload.record.equals(solved.record),"terminal durable replay");
   check(!controller.undo(terminalReload).solved,"engine undo from solved");
   System.out.println(band+" actual JNI generate, edit, undo, restart, reopen, terminal solve, CAS, uncertain-write recovery");
  }
  Identity id=new Identity("beginner","42");List<Action> full=new ArrayList<Action>();
  for(int i=0;i<4096;i++)full.add(new Action(23,i%2==0?1:0));
  Board limit=client.open(new Record(id,full));
  check(limit.record.history.equals(full)&&limit.editableEdgeIDs.isEmpty()&&limit.canUndo,"real 4096-action response");
  check(client.undo(limit.record).record.history.size()==4095,"full history undo");
  List<Action> overflow=new ArrayList<Action>(full);overflow.add(new Action(23,1));reject(()->new Record(id,overflow),"history overflow");
  ClueLoopClient bad=new ClueLoopClient(q->bytes(raw(PuzzleMechanicsNative.handleClueLoopFenceV1(q)).replace("\"seed\":\"42\"","\"seed\":\"43\"")));
  reject(()->bad.generate(id),"changed native identity");
  ClueLoopClient unknown=new ClueLoopClient(q->bytes(raw(PuzzleMechanicsNative.handleClueLoopFenceV1(q)).replace("\"schemaVersion\":1","\"schemaVersion\":1,\"answer\":[]")));
  reject(()->unknown.generate(id),"answer-bearing unexpected field");
  ClueLoopClient wrongSides=new ClueLoopClient(q->bytes(raw(PuzzleMechanicsNative.handleClueLoopFenceV1(q)).replace("\"edges\":[0,13,3,12]","\"edges\":[13,0,3,12]")));
  reject(()->wrongSides.generate(id),"malformed cell-side projection");
  // Swap literal edges 0/1 *and* their cell references; geometry remains
  // coherent, so only exact immutable V1 identity detects the permutation.
  ClueLoopClient swapped=new ClueLoopClient(q->{String data=raw(PuzzleMechanicsNative.handleClueLoopFenceV1(q));
   data=replaceExact(data,"{\"from\":0,\"id\":0,\"to\":1},{\"from\":1,\"id\":1,\"to\":2}","{\"from\":1,\"id\":0,\"to\":2},{\"from\":0,\"id\":1,\"to\":1}");
   data=replaceExact(data,"\"edges\":[0,13,3,12]", "\"edges\":[1,13,3,12]");
   data=replaceExact(data,"\"edges\":[1,14,4,13]", "\"edges\":[0,14,4,13]");return bytes(data);});
  try{swapped.generate(id);throw new AssertionError("Swapped literal IDs accepted");}catch(IllegalArgumentException e){check("Literal edge identity mismatch".equals(e.getMessage()),"precise literal identity rejection");}
  ClueLoopClient missingEditable=new ClueLoopClient(q->bytes(replaceExact(raw(PuzzleMechanicsNative.handleClueLoopFenceV1(q)),"\"editableEdgeIDs\":[0,1,","\"editableEdgeIDs\":[1,")));
  try{missingEditable.generate(id);throw new AssertionError("Incomplete editable accepted");}catch(IllegalArgumentException e){check("Incomplete or reordered editable projection".equals(e.getMessage()),"precise editable projection rejection");}
  System.out.println("Real 4096-action history, exact UInt64 identity, strict legacy/new parser and malformed response fences passed.");
 }
}
