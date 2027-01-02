package com.mohanpednekar.puzzlemechanics.dedicated;

/** Exact version-one SQLite inventory, shared by Android and pure host witnesses.
 * Unknown objects/definitions are never migrated or treated as an empty store. */
public final class DedicatedSqliteSchema {
 public static final String INVENTORY_SQL="SELECT type,name,tbl_name,sql FROM sqlite_master ORDER BY type,name";
 public static final String META_SQL="CREATE TABLE dedicated_meta (id INTEGER PRIMARY KEY CHECK(id=1), epoch TEXT NOT NULL)";
 public static final String RECORD_SQL="CREATE TABLE dedicated_record (owner_namespace TEXT NOT NULL, slot TEXT NOT NULL, occurrence TEXT NOT NULL, family TEXT NOT NULL, recipe INTEGER NOT NULL CHECK(recipe=1), revision INTEGER NOT NULL CHECK(revision>0), payload BLOB NOT NULL CHECK(typeof(payload)='blob' AND length(payload) BETWEEN 1 AND 32768), PRIMARY KEY(owner_namespace,slot,occurrence,family))";
 private static final String ANDROID_METADATA_SQL="CREATE TABLE android_metadata (locale TEXT)";
 private int seen;
 public void accept(String type,String name,String table,String sql){
  final int flag;
  if("table".equals(type)&&"dedicated_meta".equals(name)&&name.equals(table)&&META_SQL.equals(sql))flag=1;
  else if("table".equals(type)&&"dedicated_record".equals(name)&&name.equals(table)&&RECORD_SQL.equals(sql))flag=2;
  else if("index".equals(type)&&"sqlite_autoindex_dedicated_record_1".equals(name)&&"dedicated_record".equals(table)&&sql==null)flag=4;
  else if("table".equals(type)&&"android_metadata".equals(name)&&name.equals(table)&&ANDROID_METADATA_SQL.equals(sql))flag=8;
  else throw new IllegalArgumentException("Unknown dedicated database schema object");
  if((seen&flag)!=0)throw new IllegalArgumentException("Duplicate dedicated database schema object");
  seen|=flag;
 }
 public void finish(){if((seen&7)!=7)throw new IllegalArgumentException("Incomplete dedicated database schema");}
}
