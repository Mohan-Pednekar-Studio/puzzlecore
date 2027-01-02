package com.mohanpednekar.puzzlemechanics.dedicated;

import com.mohanpednekar.puzzlemechanics.clueloop.ClueLoopClient;
import com.mohanpednekar.puzzlemechanics.clueloop.ClueLoopController;
import com.mohanpednekar.puzzlemechanics.bridgenetwork.BridgeNetworkClient;
import com.mohanpednekar.puzzlemechanics.bridgenetwork.BridgeNetworkController;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Objects;

/** Neutral Android binding, not a catalogue or a generic JNI/board dispatcher. */
public final class DedicatedFamilyHost {
 public enum Family {
  CLUE_LOOP_FENCE("clueLoopFence"), BRIDGE_NETWORK("bridgeNetwork");
  public final String wireID;
  Family(String wireID){this.wireID=wireID;}
  public static Family require(String literal){
   for(Family f:values())if(f.wireID.equals(literal))return f;
   throw new IllegalArgumentException("Unknown dedicated family");
  }
 }
 /** Structured persistence key. Never concatenate or omit the family field. */
 public static final class Key {
  public final String ownerNamespace,slot,occurrence;
  public final Family family;
  public Key(String ownerNamespace,String slot,String occurrence,Family family){
   this.ownerNamespace=field(ownerNamespace);this.slot=field(slot);this.occurrence=field(occurrence);this.family=Objects.requireNonNull(family);
  }
  @Override public boolean equals(Object o){return o instanceof Key&&ownerNamespace.equals(((Key)o).ownerNamespace)&&slot.equals(((Key)o).slot)&&occurrence.equals(((Key)o).occurrence)&&family==((Key)o).family;}
  @Override public int hashCode(){return Objects.hash(ownerNamespace,slot,occurrence,family);}
 }
 /** Literal accepted input pair; value semantics belong to its record's family. */
 public static final class Input {
  public final int edge,value;
  public Input(int edge,int value){this.edge=edge;this.value=value;}
  @Override public boolean equals(Object o){return o instanceof Input&&edge==((Input)o).edge&&value==((Input)o).value;}
  @Override public int hashCode(){return Objects.hash(edge,value);}
 }
 /** Storage DTO, not a new wire format or portable legacy save. */
 public static final class Record {
  public final Family family;
  public final int recipeVersion;
  public final String difficulty,seed;
  public final List<Input> history;
  public Record(Family family,int recipeVersion,String difficulty,String seed,List<Input> history){
   this.family=Objects.requireNonNull(family);
   if(recipeVersion!=1||history==null)throw new IllegalArgumentException("Unsupported record recipe or history");
   this.recipeVersion=recipeVersion;this.difficulty=difficulty;this.seed=seed;
   // Delegate literal identity/action DTO validation to each established
   // dedicated client. Only the Swift engine can accept/replay the history.
   int max=family==Family.CLUE_LOOP_FENCE?ClueLoopClient.MAX_HISTORY:BridgeNetworkClient.MAX_HISTORY;
   if(history.size()>max)throw new IllegalArgumentException("History exceeds dedicated bound");
   ArrayList<Input> copy=new ArrayList<Input>(history);
   if(copy.size()>max)throw new IllegalArgumentException("History exceeds dedicated bound");
   if(family==Family.CLUE_LOOP_FENCE){
    new ClueLoopClient.Identity(difficulty,seed);
    for(Input input:copy){Objects.requireNonNull(input);new ClueLoopClient.Action(input.edge,input.value);}
   }else{
    new BridgeNetworkClient.Identity(difficulty,seed);
    for(Input input:copy){Objects.requireNonNull(input);new BridgeNetworkClient.Action(input.edge,input.value);}
   }
   this.history=Collections.unmodifiableList(copy);
  }
  @Override public boolean equals(Object o){return o instanceof Record&&family==((Record)o).family&&recipeVersion==((Record)o).recipeVersion&&difficulty.equals(((Record)o).difficulty)&&seed.equals(((Record)o).seed)&&history.equals(((Record)o).history);}
  @Override public int hashCode(){return Objects.hash(family,recipeVersion,difficulty,seed,history);}
 }
 /** Explicit observed missing or existing record, with a durable non-ABA revision. */
 public static final class Observation {
  public final Key key;public final String revision;public final Record record;
  public Observation(Key key,String revision,Record record){
   this.key=Objects.requireNonNull(key);this.revision=field(revision);
   if(record!=null&&record.family!=key.family)throw new IllegalArgumentException("Wrong record family for key");
   this.record=record;
  }
  @Override public boolean equals(Object o){return o instanceof Observation&&key.equals(((Observation)o).key)&&revision.equals(((Observation)o).revision)&&Objects.equals(record,((Observation)o).record);}
  @Override public int hashCode(){return Objects.hash(key,revision,record);}
 }
 public interface Store {
  /** Scoped authoritative observation; never return null for a missing record. */
  Observation read(Key key)throws Exception;
  /**
   * One atomic durable compare-and-set of the exact key, revision and record.
   * Return actual committed observation (fresh never-reused revision), null only
   * on definitely no-write conflict, or throw on unknown outcome. No retries.
   */
  Observation compareAndSet(Observation expected,Record candidate)throws Exception;
 }
 private final Key key;
 private final ClueLoopController clue;
 private final BridgeNetworkController bridge;
 private DedicatedFamilyHost(Key key,ClueLoopController clue,BridgeNetworkController bridge){this.key=key;this.clue=clue;this.bridge=bridge;}
 public Key key(){return key;}
 public Family family(){return key.family;}
 /** Type-safe access to exactly the selected controller, no family fallback. */
 public ClueLoopController clueLoop(){
  if(clue==null)throw new IllegalStateException("Host is not Clue Loop");
  return clue;
 }
 public BridgeNetworkController bridgeNetwork(){
  if(bridge==null)throw new IllegalStateException("Host is not Bridge Network");
  return bridge;
 }
 /** Worker thread: check the actual selected family's dedicated JNI capabilities.
  * Does not load a stored record, create a puzzle, or claim product admission. */
 public static DedicatedFamilyHost bind(String literalFamily,String ownerNamespace,String slot,String occurrence,Store store){
  Key key=new Key(ownerNamespace,slot,occurrence,Family.require(literalFamily));Objects.requireNonNull(store);
  switch(key.family){
   case CLUE_LOOP_FENCE:{
    ClueLoopClient engine=new ClueLoopClient();engine.checkCapabilities();
    return new DedicatedFamilyHost(key,new ClueLoopController(engine,clueStore(key,store)),null);
   }
   case BRIDGE_NETWORK:{
    BridgeNetworkClient engine=new BridgeNetworkClient();engine.checkCapabilities();
    BridgeNetworkController.Scope scope=new BridgeNetworkController.Scope(ownerNamespace,slot,occurrence);
    return new DedicatedFamilyHost(key,null,new BridgeNetworkController(engine,bridgeStore(key,scope,store),scope));
   }
   default:throw new IllegalArgumentException("Unsupported dedicated family");
  }
 }
 private static String field(String value){
  if(value==null||value.isEmpty()||value.length()>256)throw new IllegalArgumentException("Invalid scoped field");
  return value;
 }
 private static Observation observed(Key key,Observation observation){
  if(observation==null||!key.equals(observation.key))throw new IllegalStateException("Wrong or missing scoped observation");
  return observation;
 }
 private static Observation ack(Key key,Observation expected,Record candidate,Observation saved){
  if(saved==null)return null;
  observed(key,saved);
  if(saved.revision.equals(expected.revision)||!candidate.equals(saved.record))throw new IllegalStateException("Unconfirmed scoped receipt");
  return saved;
 }
 private static Record fromClue(ClueLoopClient.Record record){
  if(record==null)return null;
  List<Input> inputs=new ArrayList<Input>();
  for(ClueLoopClient.Action a:record.history)inputs.add(new Input(a.edge,a.mark));
  return new Record(Family.CLUE_LOOP_FENCE,1,record.identity.difficulty,record.identity.seed,inputs);
 }
 private static ClueLoopClient.Record toClue(Record record){
  if(record==null)return null;
  if(record.family!=Family.CLUE_LOOP_FENCE)throw new IllegalStateException("Wrong Clue Loop record");
  List<ClueLoopClient.Action> inputs=new ArrayList<ClueLoopClient.Action>();
  for(Input a:record.history)inputs.add(new ClueLoopClient.Action(a.edge,a.value));
  return new ClueLoopClient.Record(new ClueLoopClient.Identity(record.difficulty,record.seed),inputs);
 }
 private static Record fromBridge(BridgeNetworkClient.Record record){
  if(record==null)return null;
  List<Input> inputs=new ArrayList<Input>();
  for(BridgeNetworkClient.Action a:record.history)inputs.add(new Input(a.edge,a.count));
  return new Record(Family.BRIDGE_NETWORK,1,record.identity.difficulty,record.identity.seed,inputs);
 }
 private static BridgeNetworkClient.Record toBridge(Record record){
  if(record==null)return null;
  if(record.family!=Family.BRIDGE_NETWORK)throw new IllegalStateException("Wrong Bridge Network record");
  List<BridgeNetworkClient.Action> inputs=new ArrayList<BridgeNetworkClient.Action>();
  for(Input a:record.history)inputs.add(new BridgeNetworkClient.Action(a.edge,a.value));
  return new BridgeNetworkClient.Record(new BridgeNetworkClient.Identity(record.difficulty,record.seed),inputs);
 }
 private static ClueLoopController.Store clueStore(final Key key,final Store store){
  return new ClueLoopController.Store(){
   @Override public ClueLoopController.Observation read()throws Exception{
    Observation current=observed(key,store.read(key));
    return new ClueLoopController.Observation(current.revision,toClue(current.record));
   }
   @Override public ClueLoopController.Observation compareAndSet(ClueLoopController.Observation prior,ClueLoopClient.Record next)throws Exception{
    Observation expected=new Observation(key,prior.version,fromClue(prior.record));
    Record candidate=fromClue(Objects.requireNonNull(next));
    Observation saved=ack(key,expected,candidate,store.compareAndSet(expected,candidate));
    return saved==null?null:new ClueLoopController.Observation(saved.revision,toClue(saved.record));
   }
  };
 }
 private static BridgeNetworkController.Store bridgeStore(final Key key,final BridgeNetworkController.Scope scope,final Store store){
  return new BridgeNetworkController.Store(){
   @Override public BridgeNetworkController.Observation read(BridgeNetworkController.Scope requested)throws Exception{
    if(!scope.equals(requested))throw new IllegalStateException("Incorrect bridge scope");
    Observation current=observed(key,store.read(key));
    return new BridgeNetworkController.Observation(scope,current.revision,toBridge(current.record));
   }
   @Override public BridgeNetworkController.Observation compareAndSet(BridgeNetworkController.Observation prior,BridgeNetworkClient.Record next)throws Exception{
    if(!scope.equals(prior.scope))throw new IllegalStateException("Incorrect bridge scope");
    Observation expected=new Observation(key,prior.version,fromBridge(prior.record));
    Record candidate=fromBridge(Objects.requireNonNull(next));
    Observation saved=ack(key,expected,candidate,store.compareAndSet(expected,candidate));
    return saved==null?null:new BridgeNetworkController.Observation(scope,saved.revision,toBridge(saved.record));
   }
  };
 }
}
