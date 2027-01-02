package com.mohanpednekar.puzzlemechanics.bridgenetwork;
import com.mohanpednekar.puzzlemechanics.PuzzleMechanicsNative;
import com.mohanpednekar.puzzlemechanics.bridgenetwork.BridgeNetworkClient.Action;
import com.mohanpednekar.puzzlemechanics.bridgenetwork.BridgeNetworkClient.Board;
import com.mohanpednekar.puzzlemechanics.bridgenetwork.BridgeNetworkClient.Edge;
import com.mohanpednekar.puzzlemechanics.bridgenetwork.BridgeNetworkClient.Identity;
import com.mohanpednekar.puzzlemechanics.bridgenetwork.BridgeNetworkClient.Record;
import com.mohanpednekar.puzzlemechanics.bridgenetwork.BridgeNetworkController.Scope;
import com.mohanpednekar.puzzlemechanics.bridgenetwork.BridgeNetworkController.Observation;
import java.nio.charset.StandardCharsets;
import java.util.*;

/** Pure signature/bounds tests and actual host JNI (not Android device or real consumer storage). */
public final class BridgeNetworkNativeWitness {
 interface Work {void run()throws Exception;}
 static void check(boolean b,String message){if(!b)throw new AssertionError(message);}
 static void reject(Work work,String message)throws Exception{
  try{work.run();}catch(IllegalArgumentException|IllegalStateException e){return;}
  throw new AssertionError("Accepted "+message);
 }
 static final Scope ONE=new Scope("fixture","first","occurrence"),TWO=new Scope("fixture","second","occurrence");
 static final class Memory implements BridgeNetworkController.Store {
  final Map<Scope,Observation> records=new HashMap<Scope,Observation>();
  int writes,revision;boolean stale,uncertain,wrongRead,wrongAck;
  @Override public Observation read(Scope scope){
   if(wrongRead)scope=TWO;
   Observation current=records.get(scope);
   return current==null?new Observation(scope,"0",null):current;
  }
  @Override public Observation compareAndSet(Observation expected,Record next){
   if(stale){stale=false;records.put(expected.scope,new Observation(expected.scope,Integer.toString(++revision),expected.record));}
   if(!expected.equals(read(expected.scope)))return null;
   writes++;Observation saved=new Observation(expected.scope,Integer.toString(++revision),next);records.put(expected.scope,saved);
   if(uncertain){uncertain=false;throw new IllegalStateException("Lost acknowledgment after write");}
   if(wrongAck){wrongAck=false;return new Observation(TWO,saved.version,saved.record);}
   return saved;
  }
 }
 static byte[] bytes(String s){return s.getBytes(StandardCharsets.UTF_8);}
 static String raw(byte[] b){return new String(b,StandardCharsets.UTF_8);}
 static String replaceExact(String data,String old,String next){check(data.contains(old),"Missing actual fixture field: "+old);return data.replace(old,next);}
 static String edge(Edge e,int id){return "{\"from\":"+e.from+",\"id\":"+id+",\"to\":"+e.to+"}";}
 static void gateLifecycle(){
  BridgeNetworkWorkGate gate=new BridgeNetworkWorkGate();check(gate.begin()==null,"no detached task");
  gate.attach();BridgeNetworkWorkGate.Ticket old=gate.begin();check(old!=null,"attached task");
  gate.detach();check(gate.hasOutstanding()&&!gate.canStart(),"detach retains outstanding task");
  gate.attach();check(gate.begin()==null,"reattach cannot race non-FIFO queued work");
  check(gate.complete(old)==BridgeNetworkWorkGate.Completion.STALE_ATTACHED,"stale attached callback requests recovery only");
  BridgeNetworkWorkGate.Ticket recovery=gate.begin();check(recovery!=null,"single authoritative recovery");
  check(gate.complete(old)==BridgeNetworkWorkGate.Completion.IGNORED&&gate.hasOutstanding(),"old callback cannot release new work");
  gate.detach();check(gate.complete(recovery)==BridgeNetworkWorkGate.Completion.STALE_DETACHED,"detached callback cannot render or recover");
  gate.attach();BridgeNetworkWorkGate.Ticket fresh=gate.begin();check(gate.complete(fresh)==BridgeNetworkWorkGate.Completion.CURRENT,"fresh epoch renders");
  BridgeNetworkWorkGate.Confirmation cancelled=gate.beginConfirmation();check(cancelled!=null&&gate.begin()==null,"confirmation blocks worker");
  check(gate.completeConfirmation(cancelled),"cancel consumes exact dialog");
  BridgeNetworkWorkGate.Confirmation newer=gate.beginConfirmation();
  check(!gate.completeConfirmation(cancelled)&&gate.isConfirming(),"old duplicate cannot accept newer dialog");
  gate.detach();gate.attach();check(!gate.completeConfirmation(newer),"detached dialog callback invalid");
  BridgeNetworkWorkGate.Confirmation current=gate.beginConfirmation();
  check(!gate.completeConfirmation(newer)&&gate.completeConfirmation(current),"old detached callback leaves new dialog intact");
  check(!gate.completeConfirmation(current)&&gate.canStart(),"duplicate current callback ignored");
 }
 static void actualLifecycle(BridgeNetworkClient client)throws Exception{
  BridgeNetworkWorkGate gate=new BridgeNetworkWorkGate();Memory store=new Memory();BridgeNetworkController controller=new BridgeNetworkController(client,store,ONE);
  Identity id=new Identity("beginner","42");gate.attach();BridgeNetworkWorkGate.Ticket opening=gate.begin();
  // A deliberately delayed executor task; reattachment cannot enqueue another
  // reload/generate ahead of it, even if the executor is not FIFO.
  List<Work> queue=new ArrayList<Work>();queue.add(()->{check(controller.reload()==null,"actual missing slot");controller.generate(id);});
  gate.detach();gate.attach();check(gate.begin()==null&&queue.size()==1,"no competing recovery before old worker completes");
  queue.remove(0).run();check(store.writes==1,"one durable generation from requested input");
  check(gate.complete(opening)==BridgeNetworkWorkGate.Completion.STALE_ATTACHED,"stale epoch must not render");
  BridgeNetworkWorkGate.Ticket recovery=gate.begin();Board restored=controller.reload();
  check(restored.record.identity.equals(id)&&store.writes==1,"fresh authoritative replay only, no duplicate generate");
  check(gate.complete(recovery)==BridgeNetworkWorkGate.Completion.CURRENT,"fresh attachment presents restored board");
  System.out.println("Actual JNI delayed open + detach/reattach gate + one durable generation/recovery passed (host lifecycle model).");
 }
 static void pure()throws Exception{
  gateLifecycle();
  reject(()->new Identity("beginner","042"),"seed leading zero");
  reject(()->new Identity("easy","18446744073709551616"),"UInt64 overflow");
  reject(()->new Identity("hard","42"),"unadmitted band");
  reject(()->new Action(-1,0),"negative edge");
  reject(()->new Action(BridgeNetworkClient.MAX_EDGES,0),"edge overflow");
  reject(()->new Action(0,3),"invalid count");
  Identity id=new Identity("easy","18446744073709551615");
  List<Action> moves=new ArrayList<Action>();moves.add(new Action(0,1));
  Record record=new Record(id,moves);moves.clear();
  check(record.history.size()==1,"immutable input copy");
  try{record.history.clear();throw new AssertionError("Mutable accepted input");}catch(UnsupportedOperationException expected){}
  List<Action> oversized=new ArrayList<Action>(Collections.nCopies(4097,new Action(0,1)));
  reject(()->new Record(id,oversized),"history overflow");
  check(!ONE.equals(TWO),"slot distinguishes scope");
  check(!ONE.equals(new Scope("fixture","first","different")),"occurrence distinguishes scope");
  reject(()->new Scope("fixture","","occurrence"),"empty slot");
  reject(()->new Observation(ONE,"",null),"missing version");
  // No successful engine response is fabricated by pure tests.
  BridgeNetworkClient invalid=new BridgeNetworkClient(q->bytes("{\"schemaVersion\":1,\"error\":\"invalidRequest\"}"));
  reject(()->invalid.generate(id),"explicit engine error");
  BridgeNetworkClient excessive=new BridgeNetworkClient(q->new byte[65537]);
  reject(()->excessive.generate(id),"response byte overflow");
  System.out.println("Pure identity, scope, immutable history, bounds and explicit error checks passed (no native engine claim).");
 }
 public static void main(String[] args)throws Exception{
  pure();if(args.length==1&&"--pure".equals(args[0]))return;
  BridgeNetworkClient client=new BridgeNetworkClient();client.checkCapabilities();actualLifecycle(client);
  for(String band:Arrays.asList("beginner","easy")){
   Identity id=new Identity(band,"42");
   Memory store=new Memory();BridgeNetworkController controller=new BridgeNetworkController(client,store,ONE);
   check(controller.reload()==null,"actual empty slot");
   Board first=controller.generate(id);check(first.islands.size()>=2&&first.islands.size()<=10&&!first.edges.isEmpty(),"actual geometry");
   check(first.samePuzzle(client.open(first.record)),"exact seed geometry");
   reject(()->controller.generate(id),"overwrite stored puzzle");
   int edge=0;check(first.legalCounts.get(edge).equals(Arrays.asList(1,2)),"actual none to single/double");
   Board single=controller.setCount(first,new Action(edge,1));
   check(single.counts.get(edge)==1&&single.record.history.size()==1&&store.writes==2,"actual single commit");
   reject(()->client.setCount(single.record,new Action(edge,1)),"native no-op");
   reject(()->controller.setCount(single,new Action(edge,1)),"controller no-op");
   reject(()->controller.setCount(first,new Action(edge,2)),"stale display");
   check(store.writes==2&&controller.snapshot()==single,"no-op no write");
   Board doubled=controller.setCount(single,new Action(edge,2));
   check(doubled.counts.get(edge)==2&&doubled.record.history.size()==2,"actual double");
   if("beginner".equals(band))check(doubled.islandConflicts.contains(1)&&!doubled.solved,"actual direct overfilled clue");
   Board cleared=controller.setCount(doubled,new Action(edge,0));
   check(cleared.counts.get(edge)==0&&cleared.record.history.size()==3,"actual clear");
   Board undone=controller.undo(cleared);check(undone.counts.get(edge)==2&&undone.record.equals(doubled.record),"actual undo");
   BridgeNetworkController reopened=new BridgeNetworkController(client,store,ONE);
   Board loaded=reopened.reload();check(loaded.record.equals(undone.record)&&loaded.samePuzzle(undone)&&loaded.counts.equals(undone.counts),"actual replay");
   BridgeNetworkController.RestartTicket cancelled=controller.captureRestartTicket(undone);int writes=store.writes;
   controller.restart(cancelled,false);check(store.writes==writes,"cancel no commit");
   reject(()->controller.restart(cancelled,true),"reused restart ticket");
   BridgeNetworkController.RestartTicket old=controller.captureRestartTicket(undone);
   Board changed=controller.setCount(undone,new Action(edge,1));
   reject(()->controller.restart(old,true),"expired restart ticket");
   Board reset=controller.restart(controller.captureRestartTicket(changed),true);
   check(reset.record.history.isEmpty()&&reset.counts.equals(first.counts),"confirmed exact restart");
   // ABA: old reader saw a prior durable revision, even though history returns
   // to the same empty input array. The expected revision cannot be reused.
   BridgeNetworkController staleReader=new BridgeNetworkController(client,store,ONE);
   Board staleEmpty=staleReader.reload();
   Board once=controller.setCount(reset,new Action(edge,1));Board emptyAgain=controller.undo(once);
   check(emptyAgain.record.equals(staleEmpty.record),"ABA same history");
   writes=store.writes;reject(()->staleReader.setCount(staleEmpty,new Action(edge,2)),"ABA stale revision");
   check(staleReader.needsReload()&&staleReader.snapshot()==staleEmpty&&store.writes==writes,"ABA no stale write");
   Board recovered=staleReader.reload();store.uncertain=true;
   reject(()->staleReader.setCount(recovered,new Action(edge,2)),"lost commit acknowledgment");
   check(staleReader.needsReload()&&staleReader.snapshot()==recovered,"unknown write not displayed");
   writes=store.writes;reject(()->staleReader.setCount(recovered,new Action(edge,1)),"unknown write fence");
   check(store.writes==writes,"no blind retry");
   Board real=staleReader.reload();check(real.counts.get(edge)==2&&real.record.history.size()==1,"recover actual persisted input");
   store.wrongAck=true;reject(()->staleReader.setCount(real,new Action(edge,1)),"wrong-slot acknowledgment");
   check(staleReader.needsReload()&&staleReader.snapshot()==real,"wrong slot ack not displayed");
   Board saved=staleReader.reload();check(saved.counts.get(edge)==1,"authoritative recovery");
   BridgeNetworkController other=new BridgeNetworkController(client,store,TWO);
   check(other.reload()==null,"other slot empty");Board otherBoard=other.generate(id);
   other.setCount(otherBoard,new Action(edge,2));
   check(store.read(ONE).record.equals(saved.record),"slot isolation");
   store.wrongRead=true;reject(()->staleReader.reload(),"wrong-slot read");store.wrongRead=false;
   check(staleReader.needsReload(),"wrong scope fenced");check(staleReader.reload().record.equals(saved.record),"right scope reopens");
   // Existing protected seed-42 independent solver proof, test-only inputs;
   // no solution data is present in the client or rendered board.
   Board play=staleReader.snapshot();play=staleReader.restart(staleReader.captureRestartTicket(play),true);
   int[] witness="beginner".equals(band)?new int[]{1,2,1,1,1,0,2,1}:new int[]{2,1,1,1,1,1,2,1,0,1};
   for(int i=0;i<witness.length;i++)if(witness[i]>0)play=staleReader.setCount(play,new Action(i,witness[i]));
   check(play.solved&&play.canUndo&&play.islandConflicts.isEmpty(),"actual terminal solve");
   Board terminal=play;for(List<Integer> legal:terminal.legalCounts)check(legal.isEmpty(),"no terminal actions");
   writes=store.writes;reject(()->staleReader.setCount(terminal,new Action(edge,0)),"terminal edit");check(writes==store.writes,"terminal no write");
   check(staleReader.reload().solved&&!staleReader.undo(staleReader.snapshot()).solved,"terminal replay and undo");
   System.out.println(band+" actual JNI bridge counts 0/1/2, no-op, undo, restart, replay; controller CAS/ABA/lost ack/scope fixture");
  }
  Identity id=new Identity("easy","18446744073709551615");Board max=client.generate(id);
  check(max.samePuzzle(client.open(max.record)),"actual max UInt64 replay");
  List<Action> full=new ArrayList<Action>();
  for(int i=0;i<4096;i++)full.add(new Action(0,i%2==0?1:0));
  Board limit=client.open(new Record(id,full));check(limit.canUndo&&limit.record.history.equals(full),"actual full history");
  for(List<Integer> legal:limit.legalCounts)check(legal.isEmpty(),"full history terminal input fence");
  check(client.undo(limit.record).record.history.size()==4095,"actual full-history undo");
  Identity seed=new Identity("beginner","42");Board original=client.generate(seed);Edge a=original.edges.get(0),b=original.edges.get(1);
  BridgeNetworkClient swapped=new BridgeNetworkClient(q->bytes(replaceExact(raw(PuzzleMechanicsNative.handleBridgeNetworkV1(q)),edge(a,0)+","+edge(b,1),edge(b,0)+","+edge(a,1))));
  reject(()->swapped.generate(seed),"literal edge permutation despite same geometry");
  BridgeNetworkClient wrongSeed=new BridgeNetworkClient(q->bytes(replaceExact(raw(PuzzleMechanicsNative.handleBridgeNetworkV1(q)),"\"seed\":\"42\"","\"seed\":\"43\"")));
  reject(()->wrongSeed.generate(seed),"changed seed");
  BridgeNetworkClient wrongCount=new BridgeNetworkClient(q->bytes(replaceExact(raw(PuzzleMechanicsNative.handleBridgeNetworkV1(q)),"\"counts\":[0,","\"counts\":[1,")));
  reject(()->wrongCount.generate(seed),"count/history mismatch");
  BridgeNetworkClient noOpLegal=new BridgeNetworkClient(q->bytes(replaceExact(raw(PuzzleMechanicsNative.handleBridgeNetworkV1(q)),"\"legalCounts\":[[1,2]","\"legalCounts\":[[0,1]")));
  reject(()->noOpLegal.generate(seed),"no-op in legal projection");
  System.out.println("Actual full-history/UInt64 and malformed projection fences passed.");
 }
}
