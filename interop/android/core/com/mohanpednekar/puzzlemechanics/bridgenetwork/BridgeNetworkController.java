package com.mohanpednekar.puzzlemechanics.bridgenetwork;

import java.util.Objects;
import com.mohanpednekar.puzzlemechanics.bridgenetwork.BridgeNetworkClient.Action;
import com.mohanpednekar.puzzlemechanics.bridgenetwork.BridgeNetworkClient.Board;
import com.mohanpednekar.puzzlemechanics.bridgenetwork.BridgeNetworkClient.Identity;
import com.mohanpednekar.puzzlemechanics.bridgenetwork.BridgeNetworkClient.Record;

/** Serialized durable replay on a worker. Consumer owns atomic isolated storage. */
public final class BridgeNetworkController {
 public static final class Scope {
  public final String product,slot,occurrence;
  public Scope(String product,String slot,String occurrence){
   this.product=field(product);this.slot=field(slot);this.occurrence=field(occurrence);
  }
  private static String field(String s){if(s==null||s.isEmpty()||s.length()>256)throw new IllegalArgumentException("Invalid scope");return s;}
  @Override public boolean equals(Object o){return o instanceof Scope&&product.equals(((Scope)o).product)&&slot.equals(((Scope)o).slot)&&occurrence.equals(((Scope)o).occurrence);}
  @Override public int hashCode(){return Objects.hash(product,slot,occurrence);}
 }
 /** Opaque, never-reused durable version even for a missing record. */
 public static final class Observation {
  public final Scope scope;
  public final String version;
  public final Record record;
  public Observation(Scope scope,String version,Record record){
   this.scope=Objects.requireNonNull(scope);
   if(version==null||version.isEmpty()||version.length()>256)throw new IllegalArgumentException("Invalid revision");
   this.version=version;this.record=record;
  }
  @Override public boolean equals(Object o){return o instanceof Observation&&scope.equals(((Observation)o).scope)&&version.equals(((Observation)o).version)&&Objects.equals(record,((Observation)o).record);}
  @Override public int hashCode(){return Objects.hash(scope,version,record);}
 }
 public interface Store {
  Observation read(Scope scope) throws Exception;
  /** CAS on exact scope + revision + input-only record; null = definitely stale/no write,
   * exception = unknown outcome. Return the actual durable fresh observation. */
  Observation compareAndSet(Observation expected,Record candidate) throws Exception;
 }
 public static final class RestartTicket {
  private final BridgeNetworkController owner;
  private final Observation expected;
  private boolean used;
  private RestartTicket(BridgeNetworkController owner,Observation expected){this.owner=owner;this.expected=expected;}
 }
 private final BridgeNetworkClient client;
 private final Store store;
 private final Scope scope;
 private Observation committed;
 private Board board;
 private boolean needsReload=true,busy;
 public BridgeNetworkController(BridgeNetworkClient client,Store store,Scope scope){this.client=Objects.requireNonNull(client);this.store=Objects.requireNonNull(store);this.scope=Objects.requireNonNull(scope);}
 public synchronized Board snapshot(){return board;}
 public synchronized boolean needsReload(){return needsReload;}
 public synchronized Board reload() throws Exception {
  enter();
  try{
   needsReload=true;
   Observation next=observe();
   Board candidate=next.record==null?null:client.open(next.record);
   if(!next.equals(observe()))throw new IllegalStateException("Record changed during replay");
   committed=next;board=candidate;needsReload=false;return board;
  }finally{busy=false;}
 }
 public synchronized Board generate(Identity identity)throws Exception {
  enter();
  try{checkLoaded();if(committed.record!=null)throw new IllegalStateException("Existing record must not be replaced");return commit(client.generate(identity));}
  finally{busy=false;}
 }
 public synchronized Board setCount(Board expected,Action action)throws Exception {
  enter();
  try{
   checkExpected(expected);
   if(action==null||action.edge>=board.edges.size()||!board.legalCounts.get(action.edge).contains(action.count))throw new IllegalArgumentException("Action unavailable");
   return commit(client.setCount(committed.record,action));
  }finally{busy=false;}
 }
 public synchronized Board undo(Board expected)throws Exception {
  enter();try{checkExpected(expected);if(!board.canUndo)throw new IllegalArgumentException("Undo unavailable");return commit(client.undo(committed.record));}finally{busy=false;}
 }
 public synchronized RestartTicket captureRestartTicket(Board expected){return busy||needsReload||board==null||board!=expected?null:new RestartTicket(this,committed);}
 public synchronized Board restart(RestartTicket ticket,boolean confirmed)throws Exception {
  enter();
  try{
   if(ticket==null||ticket.owner!=this||ticket.used)throw new IllegalArgumentException("Invalid restart ticket");
   ticket.used=true;if(!confirmed)return board;checkBoard();
   if(!ticket.expected.equals(committed))throw new IllegalStateException("Restart preview expired");
   if(!board.canUndo)return board; // no accepted input to clear; no CAS/write
   return commit(client.restart(committed.record));
  }finally{busy=false;}
 }
 private Board commit(Board next)throws Exception{
  if(board!=null&&!board.samePuzzle(next))throw new IllegalArgumentException("Engine changed immutable puzzle");
  Observation prior=committed;
  // Fence BEFORE any durable write. Ambiguous outcomes, stale CAS and malformed
  // actual acknowledgments never become displayed state or receive blind retries.
  needsReload=true;
  Observation saved=store.compareAndSet(prior,next.record);
  if(saved==null||!scope.equals(saved.scope)||saved.version.equals(prior.version)||!next.record.equals(saved.record))throw new IllegalStateException("Record commit not confirmed");
  if(!saved.equals(observe()))throw new IllegalStateException("Record changed after commit");
  committed=saved;board=next;needsReload=false;return board;
 }
 private Observation observe()throws Exception{
  Observation o=Objects.requireNonNull(store.read(scope),"Missing store observation");
  if(!scope.equals(o.scope))throw new IllegalStateException("Wrong isolated record scope");
  return o;
 }
 private void enter(){if(busy)throw new IllegalStateException("Transaction already running");busy=true;}
 private void checkLoaded(){if(needsReload||committed==null)throw new IllegalStateException("Reload required");}
 private void checkExpected(Board expected){checkBoard();if(expected!=board)throw new IllegalStateException("Displayed board expired");}
 private void checkBoard(){checkLoaded();if(board==null||committed.record==null)throw new IllegalStateException("No puzzle");}
}
