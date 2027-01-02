package com.mohanpednekar.puzzlemechanics.dedicated.android;

import android.app.Activity;
import android.app.Instrumentation;
import android.content.Context;
import android.database.Cursor;
import android.database.sqlite.SQLiteDatabase;
import android.database.sqlite.SQLiteDatabaseLockedException;
import android.os.Build;
import android.os.Bundle;
import com.mohanpednekar.puzzlemechanics.bridgenetwork.BridgeNetworkClient;
import com.mohanpednekar.puzzlemechanics.bridgenetwork.BridgeNetworkController;
import com.mohanpednekar.puzzlemechanics.clueloop.ClueLoopClient;
import com.mohanpednekar.puzzlemechanics.clueloop.ClueLoopController;
import com.mohanpednekar.puzzlemechanics.dedicated.DedicatedFamilyHost;
import com.mohanpednekar.puzzlemechanics.dedicated.DedicatedFamilyHost.Family;
import com.mohanpednekar.puzzlemechanics.dedicated.DedicatedFamilyHost.Key;
import com.mohanpednekar.puzzlemechanics.dedicated.DedicatedFamilyHost.Observation;
import com.mohanpednekar.puzzlemechanics.dedicated.DedicatedFamilyHost.Record;
import com.mohanpednekar.puzzlemechanics.dedicated.DedicatedFamilyHost.Store;
import com.mohanpednekar.puzzlemechanics.dedicated.DedicatedRecordCodec;
import java.io.File;
import java.io.IOException;
import java.util.Arrays;
import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;

/** Instrumentable, neutral disposable target only. Not a product UI or host JVM test.
 * Requires real Android SQLite and bundled, exact JNI/Swift engine libraries. */
public final class DedicatedSqliteInstrumentedWitness extends Instrumentation {
 private static final String TARGET="com.mohanpednekar.puzzlemechanics.proof";
 private static final String DB_NAME="dedicated-practice-v1.sqlite";
 private static final String OWNER="neutral-proof";
 private static void check(boolean ok,String label){if(!ok)throw new AssertionError(label);}
 @Override public void onCreate(Bundle arguments){super.onCreate(arguments);start();}
 @Override public void onStart(){
  Bundle result=new Bundle();
  try{
   Context target=getTargetContext();
   check(TARGET.equals(target.getPackageName()),"Require disposable neutral target");
   check(Build.VERSION.SDK_INT>=26,"Require Android API26 or newer");
   File root=new File(target.getNoBackupFilesDir(),"dedicated-witness-"+UUID.randomUUID());
   check(root.mkdir(),"Fresh private fixture directory");
   runProof(root);
   result.putString("stream","\nDedicated SQLite instrumented proof passed; API "+Build.VERSION.SDK_INT+"\n");
   finish(Activity.RESULT_OK,result);
  }catch(Throwable failure){
   result.putString("stream","\nDedicated SQLite instrumented proof FAILED: "+failure+"\n");
   finish(Activity.RESULT_CANCELED,result);
  }
 }
 private static File subdir(File root,String name){
  File dir=new File(root,name);check(dir.mkdir(),"Fresh fixture scope");return dir;
 }
 private static Key key(String slot,String band,Family f){return new Key(OWNER,slot,band,f);}
 private static Observation put(Store store,Observation expected,Record candidate)throws Exception{
  Observation receipt=store.compareAndSet(expected,candidate);
  check(receipt!=null&&receipt.record.equals(candidate)&&!receipt.revision.equals(expected.revision)
        &&receipt.equals(store.read(expected.key)),"Exact fresh committed receipt");
  return receipt;
 }
 /** Capture actual accepted engine records, not invented puzzle moves. */
 private static Record[] accepted(Store store,Family f,String band)throws Exception{
  DedicatedFamilyHost host=DedicatedFamilyHost.bind(f.wireID,OWNER,"accepted",band,store);
  Record[] result=new Record[3];
  if(f==Family.CLUE_LOOP_FENCE){
   ClueLoopController controller=host.clueLoop();
   ClueLoopClient.Board board=controller.generate(new ClueLoopClient.Identity(band,"42"));
   int edge=board.editableEdgeIDs.get(0);result[0]=store.read(host.key()).record;
   board=controller.mark(board,new ClueLoopClient.Action(edge,1));result[1]=store.read(host.key()).record;
   controller.mark(board,new ClueLoopClient.Action(edge,2));result[2]=store.read(host.key()).record;
  }else{
   BridgeNetworkController controller=host.bridgeNetwork();
   BridgeNetworkClient.Board board=controller.generate(new BridgeNetworkClient.Identity(band,"42"));
   result[0]=store.read(host.key()).record;
   board=controller.setCount(board,new BridgeNetworkClient.Action(0,1));result[1]=store.read(host.key()).record;
   controller.setCount(board,new BridgeNetworkClient.Action(0,2));result[2]=store.read(host.key()).record;
  }
  check(!result[0].equals(result[1])&&!result[1].equals(result[2])&&!result[0].equals(result[2]),"Distinct actual accepted histories");
  return result;
 }
 private static Observation compete(Store store,Observation old,Record candidate,CountDownLatch ready,CountDownLatch start)throws Exception{
  ready.countDown();check(start.await(10,TimeUnit.SECONDS),"Race start timeout");
  try{return store.compareAndSet(old,candidate);}
  catch(SQLiteDatabaseLockedException locked){return null;} // authoritative read below; never retry uncertain write
 }
 private static Observation race(Store a,Store b,Key key,Record first,Record second)throws Exception{
  Observation x=a.read(key),y=b.read(key);check(x.equals(y),"Two independent observations");
  check(!first.equals(second),"Race candidates differ");
  ExecutorService pool=Executors.newFixedThreadPool(2);
  CountDownLatch ready=new CountDownLatch(2),start=new CountDownLatch(1);
  try{
   Future<Observation> fa=pool.submit(()->compete(a,x,first,ready,start));
   Future<Observation> fb=pool.submit(()->compete(b,y,second,ready,start));
   check(ready.await(10,TimeUnit.SECONDS),"Race readiness timeout");start.countDown();
   Observation ra=fa.get(30,TimeUnit.SECONDS),rb=fb.get(30,TimeUnit.SECONDS);
   check((ra!=null)!=(rb!=null),"Exactly one acknowledged writer");
   Observation winner=ra!=null?ra:rb;
   check(winner.record.equals(ra!=null?first:second)&&!winner.revision.equals(x.revision),"Correct winner and fresh revision");
   check(winner.equals(a.read(key))&&winner.equals(b.read(key)),"Authoritative reopen agrees with winner");
   return winner;
  }finally{start.countDown();pool.shutdownNow();check(pool.awaitTermination(10,TimeUnit.SECONDS),"Race workers stopped");}
 }
 private static void familyProof(File root,Family f,String band)throws Exception{
  File dir=subdir(root,f.wireID+"-"+band);
  DedicatedSqliteStore a=new DedicatedSqliteStore(dir),b=new DedicatedSqliteStore(dir);
  Record[] records=accepted(a,f,band);
  Key key=key("race",band,f);
  check(a.read(key).record==null,"Initially absent");
  Observation first=race(a,b,key,records[0],records[1]);
  Record other=first.record.equals(records[0])?records[1]:records[0];
  race(a,b,key,other,records[2]);
  Observation before=put(a,a.read(key),records[0]);
  put(b,b.read(key),records[1]);
  Observation after=put(b,b.read(key),records[0]);
  check(before.record.equals(after.record)&&!before.revision.equals(after.revision),"ABA has fresh revision");
  check(a.compareAndSet(before,records[2])==null&&after.equals(a.read(key)),"Stale ABA rejected");
  Family opposite=f==Family.CLUE_LOOP_FENCE?Family.BRIDGE_NETWORK:Family.CLUE_LOOP_FENCE;
  for(Key separate:Arrays.asList(key("race",band,opposite),key("Race",band,f),
      new Key("Neutral-proof","race",band,f),key("race",band+"-other",f))){
   Observation missing=a.read(separate);
   check(missing.record==null&&!missing.revision.equals(after.revision),"Exact binary scope/family isolation");
  }
  DedicatedSqliteStore recreated=new DedicatedSqliteStore(subdir(root,f.wireID+"-"+band+"-new-epoch"));
  check(recreated.compareAndSet(after,records[1])==null&&recreated.read(key).record==null,"Fresh database epoch rejects prior token");
 }
 private static void lostAck(File root)throws Exception{
  DedicatedSqliteStore durable=new DedicatedSqliteStore(subdir(root,"lost-ack"));
  final boolean[] lose={false};
  Store wrapped=new Store(){
   @Override public Observation read(Key k)throws Exception{return durable.read(k);}
   @Override public Observation compareAndSet(Observation old,Record candidate)throws Exception{
    Observation receipt=durable.compareAndSet(old,candidate);
    if(lose[0]&&receipt!=null){lose[0]=false;throw new IOException("Injected lost ACK after actual SQLite commit");}
    return receipt;
   }
  };
  DedicatedFamilyHost host=DedicatedFamilyHost.bind("bridgeNetwork",OWNER,"lost","beginner",wrapped);
  BridgeNetworkController controller=host.bridgeNetwork();
  BridgeNetworkClient.Board original=controller.generate(new BridgeNetworkClient.Identity("beginner","42"));
  lose[0]=true;
  try{controller.setCount(original,new BridgeNetworkClient.Action(0,1));throw new AssertionError("Lost acknowledgment accepted");}
  catch(IllegalStateException expected){}
  check(!lose[0]&&controller.needsReload()&&controller.snapshot()==original,"Unknown write fenced without display adoption");
  DedicatedFamilyHost fresh=DedicatedFamilyHost.bind("bridgeNetwork",OWNER,"lost","beginner",durable);
  check(fresh.bridgeNetwork().reload().counts.get(0)==1,"Actual committed history recovered on new host");
 }
 private static SQLiteDatabase raw(File dir,boolean readOnly){
  int mode=readOnly?SQLiteDatabase.OPEN_READONLY:SQLiteDatabase.OPEN_READWRITE;
  return SQLiteDatabase.openDatabase(new File(dir,DB_NAME).getAbsolutePath(),null,mode|SQLiteDatabase.NO_LOCALIZED_COLLATORS);
 }
 private static void hostileMetadata(File root)throws Exception{
  File dir=subdir(root,"hostile-metadata");
  DedicatedSqliteStore store=new DedicatedSqliteStore(dir);
  Record[] records=accepted(store,Family.BRIDGE_NETWORK,"beginner");
  Key key=key("protected","beginner",Family.BRIDGE_NETWORK);
  Observation prior=put(store,store.read(key),records[0]);
  // Old/hostile database metadata must never be changed at open before schema validation.
  String locale="__neutral_proof_wrong_locale__";
  try(SQLiteDatabase db=raw(dir,false)){
   db.execSQL("CREATE TABLE IF NOT EXISTS android_metadata (locale TEXT)");
   db.execSQL("DELETE FROM android_metadata");
   db.execSQL("INSERT INTO android_metadata(locale) VALUES(?)",new Object[]{locale});
  }
  check(store.read(key).equals(prior),"Canonical legacy metadata accepted without locale rewrite");
  try(SQLiteDatabase db=raw(dir,false)){
   db.execSQL("CREATE TRIGGER hostile_locale_delete AFTER DELETE ON android_metadata BEGIN DELETE FROM dedicated_record; END");
   db.execSQL("CREATE TRIGGER hostile_locale_insert AFTER INSERT ON android_metadata BEGIN DELETE FROM dedicated_record; END");
  }
  try{store.read(key);throw new AssertionError("Unknown locale trigger accepted on read");}
  catch(IOException expected){}
  try{store.compareAndSet(prior,records[1]);throw new AssertionError("Unknown locale trigger accepted on write");}
  catch(IOException expected){}
  try(SQLiteDatabase db=raw(dir,true)){
   try(Cursor c=db.rawQuery("SELECT locale FROM android_metadata",null)){
    check(c.moveToFirst()&&locale.equals(c.getString(0))&&!c.moveToNext(),"Metadata not rewritten at open");
   }
   try(Cursor c=db.rawQuery("SELECT revision,payload FROM dedicated_record WHERE owner_namespace=? AND slot=? AND occurrence=? AND family=?",
           new String[]{key.ownerNamespace,key.slot,key.occurrence,key.family.wireID})){
    check(c.moveToFirst()&&prior.revision.endsWith(":"+c.getLong(0))&&
       Arrays.equals(c.getBlob(1),DedicatedRecordCodec.encode(prior.record))&&!c.moveToNext(),"Hostile trigger never ran; exact row unchanged");
   }
   try(Cursor c=db.rawQuery("SELECT count(*) FROM dedicated_record",null)){
    check(c.moveToFirst()&&c.getLong(0)==2,"Other accepted scope unchanged");
   }
  }
 }
 private static void runProof(File root)throws Exception{
  for(Family f:Family.values())for(String band:Arrays.asList("beginner","easy"))familyProof(root,f,band);
  lostAck(root);hostileMetadata(root);
 }
}
