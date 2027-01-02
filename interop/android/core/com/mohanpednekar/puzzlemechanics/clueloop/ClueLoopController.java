package com.mohanpednekar.puzzlemechanics.clueloop;

import java.util.Objects;
import com.mohanpednekar.puzzlemechanics.clueloop.ClueLoopClient.Action;
import com.mohanpednekar.puzzlemechanics.clueloop.ClueLoopClient.Board;
import com.mohanpednekar.puzzlemechanics.clueloop.ClueLoopClient.Identity;
import com.mohanpednekar.puzzlemechanics.clueloop.ClueLoopClient.Record;

/** Synchronous serialized transactions; use a worker, not the UI thread. */
public final class ClueLoopController {
 /** Opaque consumer compare-and-set version, even for a missing record. */
 public static final class Observation {
  public final String version;
  public final Record record;
  public Observation(String version,Record record){
   if(version==null||version.isEmpty()||version.length()>256)throw new IllegalArgumentException("Invalid observation version");
   this.version=version;this.record=record;
  }
  @Override public boolean equals(Object o){return o instanceof Observation&&version.equals(((Observation)o).version)&&Objects.equals(record,((Observation)o).record);}
  @Override public int hashCode(){return Objects.hash(version,record);}
 }
 public interface Store {
  /** One isolated consumer-owned record; missing is explicit, not null observation. */
  Observation read() throws Exception;
  /**
   * Atomic durable compare-and-set of exact version and record.
   * Return the actually committed observation with a fresh never-reused
   * version; return null on stale observation. Throw if uncertain.
   */
  Observation compareAndSet(Observation expected,Record candidate) throws Exception;
 }
 public static final class RestartTicket {
  private final ClueLoopController owner;
  private final Observation expected;
  private boolean used;
  private RestartTicket(ClueLoopController owner,Observation expected){this.owner=owner;this.expected=expected;}
 }
 private final ClueLoopClient client;
 private final Store store;
 private Observation committed;
 private Board board;
 private boolean needsReload=true;
 public ClueLoopController(ClueLoopClient client,Store store){this.client=Objects.requireNonNull(client);this.store=Objects.requireNonNull(store);}
 public synchronized Board snapshot(){return board;}
 public synchronized boolean needsReload(){return needsReload;}
 /** Read/replay, never rewrite an existing or corrupt record. */
 public synchronized Board reload() throws Exception {
  needsReload=true;
  Observation next=Objects.requireNonNull(store.read(),"Missing store observation");
  Board candidate=next.record==null?null:client.open(next.record);
  if(!next.equals(store.read()))throw new IllegalStateException("Record changed during replay");
  committed=next;board=candidate;needsReload=false;return board;
 }
 /** Create only when the isolated storage slot is genuinely empty. */
 public synchronized Board generate(Identity identity)throws Exception{
  checkLoaded();if(committed.record!=null)throw new IllegalStateException("Existing record must not be replaced");
  return commit(client.generate(identity));
 }
 public synchronized Board mark(Board expected,Action action)throws Exception{checkExpected(expected);return commit(client.mark(committed.record,action));}
 public synchronized Board undo(Board expected)throws Exception{checkExpected(expected);return commit(client.undo(committed.record));}
 public synchronized RestartTicket captureRestartTicket(Board expected){return needsReload||board==null||board!=expected?null:new RestartTicket(this,committed);}
 public synchronized Board restart(RestartTicket ticket,boolean confirmed)throws Exception{
  if(ticket==null||ticket.owner!=this||ticket.used)throw new IllegalArgumentException("Invalid restart ticket");
  ticket.used=true;if(!confirmed)return board;checkBoard();
  if(!ticket.expected.equals(committed))throw new IllegalStateException("Restart preview expired");
  return commit(client.restart(committed.record));
 }
 private Board commit(Board next)throws Exception{
  if(board!=null&&!board.samePuzzle(next))throw new IllegalArgumentException("Engine changed immutable puzzle");
  Observation prior=committed;
  // A write may fail ambiguously even after persistence. Never retry blind or
  // display an unconfirmed candidate; recover by reading and replaying.
  needsReload=true;
  Observation saved=store.compareAndSet(prior,next.record);
  if(saved==null||saved.version.equals(prior.version)||!next.record.equals(saved.record))throw new IllegalStateException("Record commit not confirmed");
  if(!saved.equals(store.read()))throw new IllegalStateException("Record changed after commit");
  committed=saved;board=next;needsReload=false;return board;
 }
 private void checkLoaded(){if(needsReload||committed==null)throw new IllegalStateException("Reload required");}
 private void checkExpected(Board expected){checkBoard();if(expected!=board)throw new IllegalStateException("Displayed board expired");}
 private void checkBoard(){checkLoaded();if(board==null||committed.record==null)throw new IllegalStateException("No puzzle");}
}
