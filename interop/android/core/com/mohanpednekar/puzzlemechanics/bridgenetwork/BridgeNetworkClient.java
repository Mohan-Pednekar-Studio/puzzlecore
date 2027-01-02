package com.mohanpednekar.puzzlemechanics.bridgenetwork;
import com.mohanpednekar.puzzlemechanics.PuzzleMechanicsNative;
import com.mohanpednekar.puzzlemechanics.jigsaw.JigsawJson;
import java.math.BigInteger;
import java.nio.charset.StandardCharsets;
import java.util.*;

/** Dedicated V1 transport and immutable projection, not a puzzle reducer. */
public final class BridgeNetworkClient {
 public static final int MAX_HISTORY=4096,MAX_REQUEST=32768,MAX_RESPONSE=65536,MAX_EDGES=18,NONE=0,SINGLE=1,DOUBLE=2;
 public interface Transport { byte[] handle(byte[] request); }
 private final Transport transport;
 public BridgeNetworkClient(){this(PuzzleMechanicsNative::handleBridgeNetworkV1);}
 public BridgeNetworkClient(Transport transport){this.transport=Objects.requireNonNull(transport);}
 public static final class Identity {
  public final String difficulty,seed;
  public Identity(String difficulty,String seed){
   require("beginner".equals(difficulty)||"easy".equals(difficulty),"Unsupported difficulty");
   require(seed!=null&&seed.matches("0|[1-9][0-9]{0,19}")&&new BigInteger(seed).bitLength()<=64,"Invalid seed");
   this.difficulty=difficulty;this.seed=seed;
  }
  @Override public boolean equals(Object o){return o instanceof Identity&&difficulty.equals(((Identity)o).difficulty)&&seed.equals(((Identity)o).seed);}
  @Override public int hashCode(){return Objects.hash(difficulty,seed);}
 }
 public static final class Action {
  public final int edge,count;
  public Action(int edge,int count){require(edge>=0&&edge<MAX_EDGES&&count>=0&&count<=2,"Invalid action");this.edge=edge;this.count=count;}
  @Override public boolean equals(Object o){return o instanceof Action&&edge==((Action)o).edge&&count==((Action)o).count;}
  @Override public int hashCode(){return Objects.hash(edge,count);}
 }
 public static final class Record {
  public final Identity identity;
  public final List<Action> history;
  public Record(Identity identity,List<Action> history){
   this.identity=Objects.requireNonNull(identity);
   require(history!=null&&history.size()<=MAX_HISTORY,"Invalid history");
   ArrayList<Action> copy=new ArrayList<Action>(history);
   for(Action action:copy)require(action!=null,"Invalid history item");
   this.history=Collections.unmodifiableList(copy);
  }
  @Override public boolean equals(Object o){return o instanceof Record&&identity.equals(((Record)o).identity)&&history.equals(((Record)o).history);}
  @Override public int hashCode(){return Objects.hash(identity,history);}
 }
 public static final class Island {
  public final int id,row,column,clue;
  private Island(int id,int row,int column,int clue){this.id=id;this.row=row;this.column=column;this.clue=clue;}
  @Override public boolean equals(Object o){return o instanceof Island&&id==((Island)o).id&&row==((Island)o).row&&column==((Island)o).column&&clue==((Island)o).clue;}
  @Override public int hashCode(){return Objects.hash(id,row,column,clue);}
 }
 public static final class Edge {
  public final int id,from,to;
  private Edge(int id,int from,int to){this.id=id;this.from=from;this.to=to;}
  @Override public boolean equals(Object o){return o instanceof Edge&&id==((Edge)o).id&&from==((Edge)o).from&&to==((Edge)o).to;}
  @Override public int hashCode(){return Objects.hash(id,from,to);}
 }
 public static final class Board {
  public final Record record;
  public final int size;
  public final List<Island> islands;
  public final List<Edge> edges;
  public final List<Integer> counts,islandConflicts;
  public final List<List<Integer>> legalCounts;
  public final boolean solved,canUndo;
  private Board(Record record,Map<?,?> b){
   this.record=record;keys(b,"size","islands","edges","counts","legalCounts","islandConflicts","solved","canUndo");
   size=integer(b.get("size"),5,5);
   List<?> raw=array(b.get("islands"),2,10);ArrayList<Island> nodes=new ArrayList<Island>();int prev=-1;
   for(int i=0;i<raw.size();i++){
    Map<?,?> item=object(raw.get(i));keys(item,"id","row","column","clue");
    int id=integer(item.get("id"),i,i),row=integer(item.get("row"),0,size-1),col=integer(item.get("column"),0,size-1),clue=integer(item.get("clue"),1,8);
    require(row*size+col>prev,"Noncanonical island coordinates");prev=row*size+col;nodes.add(new Island(id,row,col,clue));
   }
   islands=Collections.unmodifiableList(nodes);
   // Validate only literal presentation identity: each row-major origin's
   // immediate right neighbour, then immediate lower neighbour. Never infer
   // legal bridge counts, crossing constraints, completion or solution.
   List<Edge> expected=new ArrayList<Edge>();
   for(boolean horizontal:new boolean[]{true,false})for(Island from:islands)for(int j=from.id+1;j<islands.size();j++){
    Island to=islands.get(j);
    if(horizontal?from.row==to.row:from.column==to.column){expected.add(new Edge(expected.size(),from.id,to.id));break;}
   }
   raw=array(b.get("edges"),expected.size(),expected.size());require(!expected.isEmpty()&&expected.size()<=MAX_EDGES,"Invalid candidate inventory");
   ArrayList<Edge> actual=new ArrayList<Edge>();
   for(int i=0;i<raw.size();i++){Map<?,?> item=object(raw.get(i));keys(item,"id","from","to");
    actual.add(new Edge(integer(item.get("id"),i,i),integer(item.get("from"),0,islands.size()-1),integer(item.get("to"),0,islands.size()-1)));}
   require(actual.equals(expected),"Noncanonical candidate geometry");edges=Collections.unmodifiableList(actual);
   counts=ints(b.get("counts"),edges.size(),edges.size(),0,2,false,false);
   // Validate the transport projection against accepted literal inputs, not
   // their validity. The Swift engine alone admits/rejects actions.
   int[] last=new int[edges.size()];
   for(Action a:record.history){require(a.edge<edges.size(),"History references absent edge");last[a.edge]=a.count;}
   for(int i=0;i<last.length;i++)require(counts.get(i)==last[i],"Count/history mismatch");
   solved=bool(b.get("solved"));canUndo=bool(b.get("canUndo"));
   require(canUndo==!record.history.isEmpty(),"Undo/history mismatch");
   List<List<Integer>> legal=new ArrayList<List<Integer>>();
   raw=array(b.get("legalCounts"),edges.size(),edges.size());
   for(int i=0;i<raw.size();i++){
    List<Integer> values=ints(raw.get(i),0,2,0,2,false,true);
    require(!values.contains(counts.get(i))&&ordered(values),"Invalid legal-count projection");
    require(!(solved||record.history.size()==MAX_HISTORY)||values.isEmpty(),"Terminal projection admits moves");
    legal.add(values);
   }
   legalCounts=Collections.unmodifiableList(legal);
   islandConflicts=ints(b.get("islandConflicts"),0,islands.size(),0,islands.size()-1,false,true);
   require(ordered(islandConflicts),"Noncanonical conflict inventory");
  }
  public boolean samePuzzle(Board other){return other!=null&&record.identity.equals(other.record.identity)&&size==other.size&&islands.equals(other.islands)&&edges.equals(other.edges);}
  private static boolean ordered(List<Integer> values){for(int i=1;i<values.size();i++)if(values.get(i-1)>=values.get(i))return false;return true;}
  public boolean horizontal(int id){Edge e=edges.get(id);return islands.get(e.from).row==islands.get(e.to).row;}
 }
 public static final class WireError extends IllegalArgumentException {
  private static final long serialVersionUID=1L;
  public final String code;
  private WireError(String code){super(code);this.code=code;}
 }
 public void checkCapabilities(){
  Map<?,?> r=send("{\"schemaVersion\":1,\"family\":\"bridgeNetwork\",\"operation\":\"capabilities\"}");
  keys(r,"schemaVersion","family","recipeVersion","supportedDifficulties","size","countEncoding","maximumHistoryActions","maximumRequestBytes","maximumResponseBytes");header(r);
  require(array(r.get("supportedDifficulties"),2,2).equals(Arrays.asList("beginner","easy")),"Difficulty mismatch");
  integer(r.get("size"),5,5);integer(r.get("maximumHistoryActions"),MAX_HISTORY,MAX_HISTORY);integer(r.get("maximumRequestBytes"),MAX_REQUEST,MAX_REQUEST);integer(r.get("maximumResponseBytes"),MAX_RESPONSE,MAX_RESPONSE);
  Map<?,?> m=object(r.get("countEncoding"));keys(m,"none","single","double");integer(m.get("none"),0,0);integer(m.get("single"),1,1);integer(m.get("double"),2,2);
 }
 public Board generate(Identity identity){return request("generate",new Record(identity,Collections.<Action>emptyList()),null);}
 public Board open(Record record){return request("open",record,null);}
 public Board setCount(Record record,Action action){return request("setCount",record,Objects.requireNonNull(action));}
 public Board undo(Record record){return request("undo",record,null);}
 public Board restart(Record record){return request("restart",record,null);}
 private Board request(String operation,Record record,Action action){
  Objects.requireNonNull(record);
  StringBuilder q=new StringBuilder("{\"schemaVersion\":1,\"family\":\"bridgeNetwork\",\"operation\":\"").append(operation).append("\",\"recipeVersion\":1,\"difficulty\":").append(JigsawJson.quoteString(record.identity.difficulty)).append(",\"seed\":").append(JigsawJson.quoteString(record.identity.seed));
  if(!"generate".equals(operation)){q.append(",\"history\":[");boolean first=true;for(Action h:record.history){if(!first)q.append(',');append(q,h);first=false;}q.append(']');}
  if(action!=null){q.append(",\"input\":");append(q,action);}q.append('}');
  Map<?,?> r=send(q.toString());keys(r,"schemaVersion","family","recipeVersion","difficulty","seed","history","board");header(r);
  Identity identity=new Identity(string(r.get("difficulty")),string(r.get("seed")));require(record.identity.equals(identity),"Replay identity changed");
  List<Action> accepted=new ArrayList<Action>();
  for(Object item:array(r.get("history"),0,MAX_HISTORY)){List<?> tuple=array(item,2,2);accepted.add(new Action(integer(tuple.get(0),0,MAX_EDGES-1),integer(tuple.get(1),0,2)));}
  ArrayList<Action> expected=new ArrayList<Action>(record.history);
  switch(operation){
   case "setCount":expected.add(action);break;
   case "undo":require(!expected.isEmpty(),"Unexpected empty undo success");expected.remove(expected.size()-1);break;
   case "generate":case "restart":expected.clear();break;
   default:break;
  }
  require(accepted.equals(expected),"Engine changed accepted history");
  return new Board(new Record(identity,accepted),object(r.get("board")));
 }
 private Map<?,?> send(String text){
  byte[] q=text.getBytes(StandardCharsets.UTF_8);require(q.length<=MAX_REQUEST,"Request too large");
  Map<?,?> r=object(JigsawJson.parse(transport.handle(q),MAX_RESPONSE,MAX_HISTORY));integer(r.get("schemaVersion"),1,1);
  if(r.containsKey("error")){keys(r,"schemaVersion","error");String e=string(r.get("error"));require(Arrays.asList("requestTooLarge","invalidRequest","unsupportedSchema","unsupportedRecipe","unsupportedDifficulty","generationUnavailable","invalidInput","moveUnavailable","responseTooLarge").contains(e),"Unknown engine error");throw new WireError(e);}
  return r;
 }
 private static void header(Map<?,?> r){require("bridgeNetwork".equals(r.get("family")),"Wrong family");integer(r.get("recipeVersion"),1,1);}
 private static void append(StringBuilder b,Action a){b.append('[').append(a.edge).append(',').append(a.count).append(']');}
 private static List<Integer> ints(Object value,int minCount,int maxCount,int min,int max,boolean nullable,boolean unique){
  List<?> raw=array(value,minCount,maxCount);List<Integer> out=new ArrayList<Integer>();Set<Integer> seen=new HashSet<Integer>();
  for(Object item:raw){Integer n=item==null&&nullable?null:integer(item,min,max);require(!unique||seen.add(n),"Duplicate ID");out.add(n);}
  return Collections.unmodifiableList(out);
 }
 private static Map<?,?> object(Object o){require(o instanceof Map,"Expected object");return (Map<?,?>)o;}
 private static List<?> array(Object o,int min,int max){require(o instanceof List,"Expected array");List<?> a=(List<?>)o;require(a.size()>=min&&a.size()<=max,"Array bound");return a;}
 private static int integer(Object o,int min,int max){require(o instanceof Integer,"Expected integer");int n=(Integer)o;require(n>=min&&n<=max,"Integer bound");return n;}
 private static String string(Object o){require(o instanceof String,"Expected string");return (String)o;}
 private static boolean bool(Object o){require(o instanceof Boolean,"Expected boolean");return (Boolean)o;}
 private static void keys(Map<?,?> m,String... names){require(m.keySet().equals(new HashSet<String>(Arrays.asList(names))),"Unexpected or missing field");}
 private static void require(boolean ok,String reason){if(!ok)throw new IllegalArgumentException(reason);}
}
