package com.mohanpednekar.puzzlemechanics.bridgenetwork;

/** UI-owner lifecycle fence: one outstanding worker until its completion is observed. */
public final class BridgeNetworkWorkGate {
 public enum Completion { CURRENT, STALE_ATTACHED, STALE_DETACHED, IGNORED }
 public static final class Ticket {
  private final long epoch;
  private Ticket(long epoch){this.epoch=epoch;}
 }
 /** Opaque identity of exactly one visible confirmation dialog. */
 public static final class Confirmation {private Confirmation(){}}
 private Confirmation confirmation;
 private boolean attached;
 private long epoch;
 private Ticket outstanding;
 public void attach(){attached=true;}
 public void detach(){attached=false;epoch++;confirmation=null;} // Never release an outstanding task here.
 public boolean hasOutstanding(){return outstanding!=null;}
 public boolean isConfirming(){return confirmation!=null;}
 public boolean canStart(){return attached&&!hasOutstanding()&&!isConfirming();}
 public Confirmation beginConfirmation(){
  if(!canStart())return null;
  confirmation=new Confirmation();return confirmation;
 }
 /** Cancel, failure, and confirmation consume only the exact active dialog. */
 public boolean completeConfirmation(Confirmation ticket){
  if(!attached||ticket==null||ticket!=confirmation)return false;
  confirmation=null;return true;
 }
 public Ticket begin(){
  if(!canStart())return null;
  outstanding=new Ticket(epoch);return outstanding;
 }
 public Completion complete(Ticket ticket){
  if(ticket==null||ticket!=outstanding)return Completion.IGNORED;
  outstanding=null;
  if(!attached)return Completion.STALE_DETACHED;
  return ticket.epoch==epoch?Completion.CURRENT:Completion.STALE_ATTACHED;
 }
}
