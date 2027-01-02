package com.mohanpednekar.puzzlemechanics.dedicated;

import com.mohanpednekar.puzzlemechanics.clueloop.ClueLoopClient;
import com.mohanpednekar.puzzlemechanics.clueloop.ClueLoopController;
import com.mohanpednekar.puzzlemechanics.bridgenetwork.BridgeNetworkClient;
import com.mohanpednekar.puzzlemechanics.bridgenetwork.BridgeNetworkController;
import com.mohanpednekar.puzzlemechanics.dedicated.DedicatedFamilyHost.Family;
import com.mohanpednekar.puzzlemechanics.dedicated.DedicatedFamilyHost.Input;
import com.mohanpednekar.puzzlemechanics.dedicated.DedicatedFamilyHost.Key;
import com.mohanpednekar.puzzlemechanics.dedicated.DedicatedFamilyHost.Observation;
import com.mohanpednekar.puzzlemechanics.dedicated.DedicatedFamilyHost.Record;
import java.util.*;

/** Pure DTO bounds and actual dedicated JNI with in-memory receipt contract (not device storage). */
public final class DedicatedFamilyHostWitness {
 interface Work{void run()throws Exception;}
 static void check(boolean ok,String label){if(!ok)throw new AssertionError(label);}
 static void reject(Work work,String label)throws Exception{
  try{work.run();}catch(IllegalArgumentException|IllegalStateException e){return;}
  throw new AssertionError("Accepted "+label);
 }
 static Key key(Family f){return new Key("neutral-fixture","slot","occurrence",f);}
 static final class Memory implements DedicatedFamilyHost.Store {
  final Map<Key,Observation> records=new HashMap<Key,Observation>();
  int revisions,writes,reads;boolean stale,uncertain;Key wrongRead,wrongAck;
  Observation actual(Key k){Observation o=records.get(k);return o==null?new Observation(k,"0",null):o;}
  @Override public Observation read(Key k){reads++;return actual(wrongRead==null?k:wrongRead);}
  @Override public Observation compareAndSet(Observation expected,Record candidate){
   if(stale){stale=false;records.put(expected.key,new Observation(expected.key,Integer.toString(++revisions),expected.record));}
   if(!actual(expected.key).equals(expected))return null;
   Observation stored=new Observation(expected.key,Integer.toString(++revisions),candidate);
   records.put(expected.key,stored);writes++;
   if(uncertain){uncertain=false;throw new IllegalStateException("Lost durable acknowledgment");}
   if(wrongAck!=null){Key other=wrongAck;wrongAck=null;return actual(other);}
   return stored;
  }
 }
 static void pure()throws Exception{
  Family clue=Family.require("clueLoopFence"),bridge=Family.require("bridgeNetwork");
  check(clue==Family.CLUE_LOOP_FENCE&&bridge==Family.BRIDGE_NETWORK,"literal family matching");
  for(String bad:new String[]{"loopTree","practice","pictureJigsaw","ClueLoopFence"," bridgeNetwork","",null})reject(()->Family.require(bad),"unknown/legacy family");
  Key a=key(clue),b=key(bridge);
  check(!a.equals(b),"same owner/slot/occurrence isolated by literal family");
  check(!a.equals(new Key("other","slot","occurrence",clue)),"owner isolation");
  check(!a.equals(new Key("neutral-fixture","other","occurrence",clue)),"slot isolation");
  check(!a.equals(new Key("neutral-fixture","slot","other",clue)),"occurrence isolation");
  reject(()->new Key("","slot","occurrence",clue),"empty owner namespace");
  List<Input> source=new ArrayList<Input>();source.add(new Input(0,1));
  Record first=new Record(clue,1,"beginner","42",source);
  Record second=new Record(bridge,1,"beginner","42",source);
  source.clear();check(first.history.size()==1&&second.history.size()==1&&!first.equals(second),"literal same input not interchangeable families");
  try{first.history.clear();throw new AssertionError("Mutable history");}catch(UnsupportedOperationException expected){}
  reject(()->new Observation(b,"0",first),"cross-family receipt");
  reject(()->new Record(clue,2,"beginner","42",Collections.<Input>emptyList()),"unsupported recipe");
  reject(()->new Record(bridge,1,"easy","18446744073709551616",Collections.<Input>emptyList()),"overflow seed");
  reject(()->new Record(clue,1,"hard","42",Collections.<Input>emptyList()),"unsupported band");
  reject(()->new Record(bridge,1,"easy","42",Collections.singletonList(new Input(BridgeNetworkClient.MAX_EDGES,1))),"family-specific edge bound");
  reject(()->new Record(clue,1,"easy","42",Collections.singletonList(new Input(0,3))),"mark range");
  reject(()->new Record(clue,1,"easy","42",Collections.nCopies(4097,new Input(0,1))),"history bound");
  Memory memory=new Memory();
  reject(()->DedicatedFamilyHost.bind("loopTree","owner","slot","occurrence",memory),"no legacy dispatch");
  check(memory.reads==0&&memory.writes==0,"unknown family cannot touch storage or engine");
  System.out.println("Pure dedicated host family, scope, record, typed bounds and no legacy dispatch passed.");
 }
 public static void main(String[] args)throws Exception{
  pure();if(args.length==1&&"--pure".equals(args[0]))return;
  Memory store=new Memory();
  DedicatedFamilyHost a=DedicatedFamilyHost.bind("clueLoopFence","neutral-fixture","slot","occurrence",store);
  DedicatedFamilyHost b=DedicatedFamilyHost.bind("bridgeNetwork","neutral-fixture","slot","occurrence",store);
  check(store.reads==0&&store.writes==0,"binding actual capabilities does not create a save");
  reject(()->a.bridgeNetwork(),"wrong typed host");reject(()->b.clueLoop(),"wrong typed host");
  ClueLoopController clue=a.clueLoop();BridgeNetworkController bridge=b.bridgeNetwork();
  check(clue.reload()==null&&bridge.reload()==null,"both literal families have separate absent slots");
  ClueLoopClient.Board cb=clue.generate(new ClueLoopClient.Identity("beginner","42"));
  BridgeNetworkClient.Board bb=bridge.generate(new BridgeNetworkClient.Identity("beginner","42"));
  int clueEdge=cb.editableEdgeIDs.get(0),bridgeEdge=0;
  ClueLoopClient.Board marked=clue.mark(cb,new ClueLoopClient.Action(clueEdge,1));
  BridgeNetworkClient.Board joined=bridge.setCount(bb,new BridgeNetworkClient.Action(bridgeEdge,1));
  check(marked.marks.get(clueEdge)==1&&joined.counts.get(bridgeEdge)==1,"actual per-family meanings");
  Observation co=store.actual(a.key()),bo=store.actual(b.key());
  check(co.record.family==Family.CLUE_LOOP_FENCE&&co.record.history.equals(Collections.singletonList(new Input(clueEdge,1))),"typed clue history stored exactly");
  check(bo.record.family==Family.BRIDGE_NETWORK&&bo.record.history.equals(Collections.singletonList(new Input(bridgeEdge,1))),"typed bridge history stored exactly");
  check(store.records.size()==2&&!co.equals(bo),"no family collision");
  DedicatedFamilyHost againA=DedicatedFamilyHost.bind("clueLoopFence","neutral-fixture","slot","occurrence",store);
  DedicatedFamilyHost againB=DedicatedFamilyHost.bind("bridgeNetwork","neutral-fixture","slot","occurrence",store);
  check(againA.clueLoop().reload().record.equals(marked.record),"actual clue replay");
  check(againB.bridgeNetwork().reload().record.equals(joined.record),"actual bridge replay");
  DedicatedFamilyHost otherOwner=DedicatedFamilyHost.bind("bridgeNetwork","other-owner","slot","occurrence",store);
  check(otherOwner.bridgeNetwork().reload()==null,"same family other owner isolated");
  // Wrong-family read cannot be converted into a typed record or trigger a write.
  store.wrongRead=b.key();int writes=store.writes;
  reject(()->clue.reload(),"wrong scoped read");store.wrongRead=null;
  check(clue.needsReload()&&store.writes==writes,"wrong scoped read fenced");
  ClueLoopClient.Board loaded=clue.reload();check(loaded.record.equals(marked.record),"right scope replay");
  // Acknowledge a real same-family write with the other family's receipt.
  store.wrongAck=b.key();
  reject(()->clue.mark(loaded,new ClueLoopClient.Action(clueEdge,2)),"wrong scoped ack");
  check(clue.needsReload()&&clue.snapshot()==loaded&&store.writes==writes+1,"unknown receipt no premature display");
  check(store.actual(b.key()).equals(bo),"other family unchanged");
  ClueLoopClient.Board recovered=clue.reload();check(recovered.marks.get(clueEdge)==2,"fresh actual committed clue replay");
  // Other family has same accepted bytes after an independent set/undo ABA,
  // but stale observer's durable revision cannot be accepted.
  BridgeNetworkClient.Board staleBoard=againB.bridgeNetwork().snapshot();
  BridgeNetworkClient.Board changed=bridge.setCount(joined,new BridgeNetworkClient.Action(bridgeEdge,2));
  BridgeNetworkClient.Board same=bridge.undo(changed);
  check(same.record.equals(staleBoard.record),"same literal history after ABA");
  writes=store.writes;
  reject(()->againB.bridgeNetwork().setCount(staleBoard,new BridgeNetworkClient.Action(bridgeEdge,0)),"stale revision despite same history");
  check(againB.bridgeNetwork().needsReload()&&store.writes==writes,"no stale write");
  BridgeNetworkClient.Board fresh=againB.bridgeNetwork().reload();
  store.uncertain=true;
  reject(()->againB.bridgeNetwork().setCount(fresh,new BridgeNetworkClient.Action(bridgeEdge,2)),"lost receipt");
  check(againB.bridgeNetwork().needsReload()&&againB.bridgeNetwork().snapshot()==fresh,"lost acknowledgment fenced");
  check(againB.bridgeNetwork().reload().counts.get(bridgeEdge)==2,"fresh actual committed bridge replay");
  check(store.actual(a.key()).record.history.size()==2&&store.actual(a.key()).record.history.get(1).value==2,"clue isolated throughout bridge actions");
  System.out.println("Actual selected JNI capabilities, typed family isolation, per-family replay, wrong key/read/receipt, ABA and lost ack passed (memory Store contract only).");
 }
}
