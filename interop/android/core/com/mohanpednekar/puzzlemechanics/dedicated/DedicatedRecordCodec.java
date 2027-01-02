package com.mohanpednekar.puzzlemechanics.dedicated;

import com.mohanpednekar.puzzlemechanics.dedicated.DedicatedFamilyHost.Family;
import com.mohanpednekar.puzzlemechanics.dedicated.DedicatedFamilyHost.Input;
import com.mohanpednekar.puzzlemechanics.dedicated.DedicatedFamilyHost.Record;
import com.mohanpednekar.puzzlemechanics.jigsaw.JigsawJson;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/** Canonical local input-only payload; actual legality stays with the engine. */
public final class DedicatedRecordCodec {
 public static final int MAX_BYTES=32768;
 private static final Set<String> FIELDS=new HashSet<String>(Arrays.asList("family","recipeVersion","difficulty","seed","history"));
 private DedicatedRecordCodec(){}
 public static byte[] encode(Record r){
  if(r==null)throw new IllegalArgumentException("Missing candidate");
  StringBuilder b=new StringBuilder("{\"family\":").append(JigsawJson.quoteString(r.family.wireID))
    .append(",\"recipeVersion\":").append(r.recipeVersion)
    .append(",\"difficulty\":").append(JigsawJson.quoteString(r.difficulty))
    .append(",\"seed\":").append(JigsawJson.quoteString(r.seed)).append(",\"history\":[");
  for(Input in:r.history){if(b.charAt(b.length()-1)!= '[')b.append(',');b.append('[').append(in.edge).append(',').append(in.value).append(']');}
  byte[] bytes=b.append("]}").toString().getBytes(StandardCharsets.UTF_8);
  if(bytes.length>MAX_BYTES)throw new IllegalArgumentException("Record too large");
  return bytes;
 }
 public static Record decode(Family expected,byte[] bytes){
  Object v=JigsawJson.parse(bytes,MAX_BYTES,4096);
  if(!(v instanceof Map))throw new IllegalArgumentException("Expected record");
  Map<?,?> m=(Map<?,?>)v;
  if(!FIELDS.equals(m.keySet())||!(m.get("family") instanceof String)||!(m.get("recipeVersion") instanceof Integer)
      ||!(m.get("difficulty") instanceof String)||!(m.get("seed") instanceof String)||!(m.get("history") instanceof List))
    throw new IllegalArgumentException("Invalid record schema");
  Family family=Family.require((String)m.get("family"));
  if(family!=expected)throw new IllegalArgumentException("Cross-family record");
  List<Input> history=new ArrayList<Input>();
  for(Object item:(List<?>)m.get("history")){
   if(!(item instanceof List))throw new IllegalArgumentException("Invalid pair");
   List<?> pair=(List<?>)item;
   if(pair.size()!=2||!(pair.get(0) instanceof Integer)||!(pair.get(1) instanceof Integer))throw new IllegalArgumentException("Invalid pair");
   history.add(new Input((Integer)pair.get(0),(Integer)pair.get(1)));
  }
  Record record=new Record(family,(Integer)m.get("recipeVersion"),(String)m.get("difficulty"),(String)m.get("seed"),history);
  if(!Arrays.equals(encode(record),bytes))throw new IllegalArgumentException("Noncanonical local record bytes");
  return record;
 }
}
