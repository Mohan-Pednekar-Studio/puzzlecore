package com.mohanpednekar.puzzlemechanics.dedicated.android;

import android.content.ContentValues;
import android.database.Cursor;
import android.database.sqlite.SQLiteDatabase;
import android.database.sqlite.SQLiteDatabaseCorruptException;
import com.mohanpednekar.puzzlemechanics.dedicated.DedicatedFamilyHost.Key;
import com.mohanpednekar.puzzlemechanics.dedicated.DedicatedFamilyHost.Observation;
import com.mohanpednekar.puzzlemechanics.dedicated.DedicatedFamilyHost.Record;
import com.mohanpednekar.puzzlemechanics.dedicated.DedicatedFamilyHost.Store;
import com.mohanpednekar.puzzlemechanics.dedicated.DedicatedRecordCodec;
import com.mohanpednekar.puzzlemechanics.dedicated.DedicatedSqliteSchema;
import java.io.File;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.UUID;

/** Worker-only, framework SQLite; dedicated local input journal, no legacy migration.
 * The product supplies an application private no-backup directory and owns scope. */
public final class DedicatedSqliteStore implements Store {
 private static final String TABLE="dedicated_record";
 private static final String KEY="owner_namespace=? AND slot=? AND occurrence=? AND family=?";
 private static final String DB_NAME="dedicated-practice-v1.sqlite";
 private final File directory;
 public DedicatedSqliteStore(File noBackupDirectory){this.directory=noBackupDirectory;}
 private SQLiteDatabase open()throws IOException{
  if(directory==null||!directory.isDirectory()||!directory.canRead()||!directory.canWrite())throw new IOException("Private directory unavailable");
  File path=new File(directory,DB_NAME);
  if(path.exists()&&!path.isFile())throw new IOException("Private database path unavailable");
  // The Android default database error handler may delete corrupt databases.
  // Stop rather than delete/recreate/auto-recover a structurally corrupt store.
  // Our ASCII scope uses SQLite BINARY collation. Do not let framework locale
  // initialization rewrite metadata/reindex before the strict schema fence.
  SQLiteDatabase db=SQLiteDatabase.openDatabase(path.getAbsolutePath(),null,
    SQLiteDatabase.CREATE_IF_NECESSARY|SQLiteDatabase.NO_LOCALIZED_COLLATORS,
    corrupt->{throw new SQLiteDatabaseCorruptException("Dedicated database corrupt; recovery requires intervention");});
  try{
   // API26-compatible: explicitly request FULL before BEGIN, then verify
   // the actual pinned writer connection in the transaction below.
   db.execSQL("PRAGMA synchronous=FULL");return db;
  }catch(RuntimeException failure){db.close();throw failure;}
 }
 private static String field(String value){
  if(value==null||!value.matches("[A-Za-z0-9._:-]{1,128}"))throw new IllegalArgumentException("Unsupported durable scope field");
  return value;
 }
 private static String[] args(Key key){return new String[]{field(key.ownerNamespace),field(key.slot),field(key.occurrence),key.family.wireID};}
 private static String token(String epoch,Key key,long revision)throws Exception{
  MessageDigest hash=MessageDigest.getInstance("SHA-256");
  for(String s:args(key)){hash.update(s.getBytes(StandardCharsets.US_ASCII));hash.update((byte)0);}
  StringBuilder hex=new StringBuilder(64);
  for(byte x:hash.digest()){hex.append(Character.forDigit((x&255)>>>4,16)).append(Character.forDigit(x&15,16));}
  return epoch+":"+hex.toString()+":"+revision;
 }
 /** Called only under a write-capable transaction. Initial DB metadata must commit with schema. */
 private static String epoch(SQLiteDatabase db)throws IOException{
  // A connection can be replaced by the framework; check its effective
  // durability mode in the actual write transaction, not only at open.
  try(Cursor c=db.rawQuery("PRAGMA synchronous",null)){
   if(!c.moveToFirst()||c.getInt(0)<2)throw new IOException("Dedicated transaction lacks FULL sync");
  }
  try(Cursor c=db.rawQuery("PRAGMA journal_mode",null)){
   if(!c.moveToFirst()||!c.getString(0).matches("delete|truncate|persist|wal"))throw new IOException("Unsafe dedicated journal mode");
  }
  int version=db.getVersion();
  if(version==0){
   try(Cursor c=db.rawQuery("SELECT count(*) FROM sqlite_master WHERE substr(name,1,7) <> 'sqlite_' AND name <> 'android_metadata'",null)){
    if(!c.moveToFirst()||c.getLong(0)!=0)throw new IOException("Unknown unversioned database");
   }
   db.execSQL(DedicatedSqliteSchema.META_SQL);
   db.execSQL(DedicatedSqliteSchema.RECORD_SQL);
   ContentValues meta=new ContentValues();meta.put("id",1);meta.put("epoch",UUID.randomUUID().toString());
   db.insertOrThrow("dedicated_meta",null,meta);db.setVersion(1);
  }else if(version!=1)throw new IOException("Unsupported dedicated database schema");
  // Validate every schema object before inspecting or writing any scoped row.
  // Exact CREATE SQL includes constraints and rejects triggers or extra views/indexes.
  try(Cursor c=db.rawQuery(DedicatedSqliteSchema.INVENTORY_SQL,null)){
   DedicatedSqliteSchema schema=new DedicatedSqliteSchema();
   while(c.moveToNext()){
    if(c.getType(0)!=Cursor.FIELD_TYPE_STRING||c.getType(1)!=Cursor.FIELD_TYPE_STRING||c.getType(2)!=Cursor.FIELD_TYPE_STRING||(!c.isNull(3)&&c.getType(3)!=Cursor.FIELD_TYPE_STRING))throw new IOException("Invalid dedicated schema inventory");
    schema.accept(c.getString(0),c.getString(1),c.getString(2),c.isNull(3)?null:c.getString(3));
   }
   schema.finish();
  }catch(IllegalArgumentException ex){throw new IOException("Unknown dedicated database schema",ex);}
  try(Cursor c=db.rawQuery("SELECT id,CASE WHEN typeof(epoch)='text' AND length(epoch)=36 THEN epoch END FROM dedicated_meta",null)){
   if(!c.moveToFirst()||c.getType(0)!=Cursor.FIELD_TYPE_INTEGER||c.getLong(0)!=1||c.isNull(1))throw new IOException("Missing database generation");
   String value=c.getString(1);
   try{if(!UUID.fromString(value).toString().equals(value))throw new IOException("Invalid database generation");}
   catch(IllegalArgumentException ex){throw new IOException("Invalid database generation",ex);}
   if(c.moveToNext())throw new IOException("Ambiguous database generation");
   return value;
  }
 }
 private static final class Row {
  final long revision;final Observation observed;
  Row(long revision,Observation observed){this.revision=revision;this.observed=observed;}
 }
 private static Row row(SQLiteDatabase db,String epoch,Key key)throws Exception{
  String sql="SELECT revision,recipe,CASE WHEN typeof(payload)='blob' AND length(payload) BETWEEN 1 AND 32768 THEN payload END FROM "+TABLE+" WHERE "+KEY;
  try(Cursor c=db.rawQuery(sql,args(key))){
   if(!c.moveToFirst())return new Row(0,new Observation(key,token(epoch,key,0),null));
   if(c.getType(0)!=Cursor.FIELD_TYPE_INTEGER||c.getLong(0)<=0||c.getType(1)!=Cursor.FIELD_TYPE_INTEGER||c.getLong(1)!=1||c.isNull(2))throw new IOException("Invalid dedicated row");
   long revision=c.getLong(0);
   final Record record;
   try{record=DedicatedRecordCodec.decode(key.family,c.getBlob(2));}
   catch(IllegalArgumentException ex){throw new IOException("Invalid dedicated record; not missing",ex);}
   if(c.moveToNext())throw new IOException("Ambiguous dedicated row");
   return new Row(revision,new Observation(key,token(epoch,key,revision),record));
  }
 }
 private static ContentValues values(Key key,long revision,Record record){
  ContentValues v=new ContentValues();
  v.put("owner_namespace",key.ownerNamespace);v.put("slot",key.slot);v.put("occurrence",key.occurrence);v.put("family",key.family.wireID);
  v.put("recipe",record.recipeVersion);v.put("revision",revision);v.put("payload",DedicatedRecordCodec.encode(record));
  return v;
 }
 @Override public Observation read(Key key)throws Exception{
  args(key);
  try(SQLiteDatabase db=open()){
   db.beginTransaction();
   try{
    Observation observed=row(db,epoch(db),key).observed;
    db.setTransactionSuccessful();return observed;
   }finally{db.endTransaction();}
  }
 }
 /** The caller's accepted engine candidate is committed only on exact key/revision/record.
  * Returning null occurs only after a definitely stale comparison under SQLite's writer lock. */
 @Override public Observation compareAndSet(Observation expected,Record candidate)throws Exception{
  if(expected==null||candidate==null||candidate.family!=expected.key.family)throw new IllegalArgumentException("Invalid dedicated candidate");
  Key key=expected.key;String[] fields=args(key);
  DedicatedRecordCodec.encode(candidate);
  if(expected.record!=null&&(candidate.recipeVersion!=expected.record.recipeVersion||!candidate.seed.equals(expected.record.seed)||!candidate.difficulty.equals(expected.record.difficulty)))throw new IllegalArgumentException("Immutable puzzle identity changed");
  try(SQLiteDatabase db=open()){
   db.beginTransaction();
   try{
    String epoch=epoch(db);
    Row before=row(db,epoch,key);
    if(!before.observed.equals(expected)){db.setTransactionSuccessful();return null;}
    if(before.revision==Long.MAX_VALUE)throw new IOException("Revision exhausted");
    long revision=before.revision+1;
    ContentValues v=values(key,revision,candidate);
    if(before.revision==0){db.insertOrThrow(TABLE,null,v);}
    else{
     String[] predicate={fields[0],fields[1],fields[2],fields[3],Long.toString(before.revision)};
     if(db.update(TABLE,v,KEY+" AND revision=?",predicate)!=1)throw new IOException("Unexpected CAS update count");
    }
    Row after=row(db,epoch,key);
    Observation receipt=new Observation(key,token(epoch,key,revision),candidate);
    if(after.revision!=revision||!after.observed.equals(receipt))throw new IOException("Dedicated commit readback mismatch");
    db.setTransactionSuccessful();
    // finally/endTransaction may throw; no receipt escapes until commit returns.
    return after.observed;
   }finally{db.endTransaction();}
  }
 }
}
