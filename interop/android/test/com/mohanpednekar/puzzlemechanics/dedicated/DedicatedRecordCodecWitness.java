package com.mohanpednekar.puzzlemechanics.dedicated;

import com.mohanpednekar.puzzlemechanics.dedicated.DedicatedFamilyHost.Family;
import com.mohanpednekar.puzzlemechanics.dedicated.DedicatedFamilyHost.Input;
import com.mohanpednekar.puzzlemechanics.dedicated.DedicatedFamilyHost.Record;
import java.nio.charset.StandardCharsets;
import java.util.Collections;
import java.util.Arrays;

/** Pure literal payload fixtures; not an Android SQLite or actual puzzle replay witness. */
public final class DedicatedRecordCodecWitness {
 private static void check(boolean ok,String message){if(!ok)throw new AssertionError(message);}
 private static byte[] bytes(String v){return v.getBytes(StandardCharsets.UTF_8);}
 private static void reject(Family family,String malformed){
  try{DedicatedRecordCodec.decode(family,bytes(malformed));}catch(IllegalArgumentException expected){return;}
  throw new AssertionError("Accepted malformed record");
 }
 public static void main(String[] args)throws Exception{
  if(args.length==1&&"--schema-definitions".equals(args[0])){
   System.out.println(DedicatedSqliteSchema.INVENTORY_SQL);System.out.println(DedicatedSqliteSchema.META_SQL);System.out.println(DedicatedSqliteSchema.RECORD_SQL);return;
  }
  if(args.length==1&&"--schema-rows".equals(args[0])){
   DedicatedSqliteSchema schema=new DedicatedSqliteSchema();
   java.io.BufferedReader reader=new java.io.BufferedReader(new java.io.InputStreamReader(System.in,StandardCharsets.UTF_8));
   String line;while((line=reader.readLine())!=null){
    String[] fields=line.split("\t",-1);check(fields.length==4,"schema row width");
    for(int i=0;i<fields.length;i++)fields[i]="-".equals(fields[i])?null:new String(java.util.Base64.getDecoder().decode(fields[i]),StandardCharsets.UTF_8);
    schema.accept(fields[0],fields[1],fields[2],fields[3]);
   }
   schema.finish();return;
  }

  for(Family family:Family.values()){
   for(String band:Arrays.asList("beginner","easy")){
    String seed="18446744073709551615";
    Record record=new Record(family,1,band,seed,Collections.nCopies(4096,new Input(0,1)));
    byte[] data=DedicatedRecordCodec.encode(record);
    check(data.length<=DedicatedRecordCodec.MAX_BYTES,"bounded payload");
    check(record.equals(DedicatedRecordCodec.decode(family,data)),"all tuples and unsigned seed preserved");
    byte[] empty=DedicatedRecordCodec.encode(new Record(family,1,band,seed,Collections.<Input>emptyList()));
    String canonical=new String(empty,StandardCharsets.UTF_8);
    check(Arrays.equals(empty,DedicatedRecordCodec.encode(DedicatedRecordCodec.decode(family,empty))),"canonical round trip");
    reject(family,canonical.replace("\"recipeVersion\":1","\"recipeVersion\":2"));
    reject(family,canonical.replace("\"recipeVersion\":1","\"recipeVersion\":1,\"recipeVersion\":1"));
    reject(family,canonical.replace("\"recipeVersion\":1","\"recipeVersion\":1.0"));
    reject(family,canonical.replace("\""+seed+"\"",seed));
    reject(family,canonical.replace(seed,"18446744073709551616"));
    reject(family,canonical.replace(seed,"00"));
    for(String invalid:Arrays.asList("[[0,true]]","[[0,-1]]","[[0,2147483648]]","[[0,1,2]]","[[0,3]]","[[0,1.0]]"))
     reject(family,canonical.replace("[]",invalid));
    reject(family,canonical.substring(0,canonical.length()-1)+",\"answer\":[]}");
    reject(family,canonical+"\n"); // store writes canonical raw bytes only
    Family other=family==Family.CLUE_LOOP_FENCE?Family.BRIDGE_NETWORK:Family.CLUE_LOOP_FENCE;
    reject(other,canonical);
   }
  }
  System.out.println("Pure 4 family/band codec roundtrips (4096 tuples/max seed) and strict malformed/cross-family cases passed.");
 }
}
