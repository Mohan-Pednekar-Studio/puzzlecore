package com.mohanpednekar.puzzlemechanics.clueloop;
import com.mohanpednekar.puzzlemechanics.PuzzleMechanicsNative;
import com.mohanpednekar.puzzlemechanics.jigsaw.JigsawJson;
import java.math.BigInteger;
import java.nio.charset.StandardCharsets;
import java.util.*;

/** Dedicated V1 transport and immutable projection, not a puzzle reducer. */
public final class ClueLoopClient {
 public static final int MAX_HISTORY=4096,MAX_REQUEST=32768,MAX_RESPONSE=65536,UNSET=0,EXCLUDED=1,DRAWN=2;
 public interface Transport { byte[] handle(byte[] request); }
 private final Transport transport;
 public ClueLoopClient(){this(PuzzleMechanicsNative::handleClueLoopFenceV1);}
 public ClueLoopClient(Transport transport){this.transport=Objects.requireNonNull(transport);}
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
  public final int edge,mark;
  public Action(int edge,int mark){require(edge>=0&&edge<24&&mark>=0&&mark<=2,"Invalid action");this.edge=edge;this.mark=mark;}
  @Override public boolean equals(Object o){return o instanceof Action&&edge==((Action)o).edge&&mark==((Action)o).mark;}
  @Override public int hashCode(){return Objects.hash(edge,mark);}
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
 public static final class Board {
  public final Record record;
  public final int rows,columns;
  /** Indexed by literal IDs: vertex=(x,y), edge=(from,to), cell=(clockwise side IDs). */
  public final List<List<Integer>> vertices,edges,cells;
  public final List<Integer> clues,fixed,marks,editableEdgeIDs,clueConflicts,vertexConflicts;
  public final boolean solved,canUndo;
  private Board(Record record,Map<?,?> b){
   this.record=record;
   keys(b,"rows","columns","vertices","edges","cells","clues","fixed","marks","editableEdgeIDs","clueConflicts","vertexConflicts","solved","canUndo");
   rows=integer(b.get("rows"),3,3);columns=integer(b.get("columns"),3,3);
   vertices=tuples(b.get("vertices"),16,"x","y",0,3);
   for(int i=0;i<16;i++)require(vertices.get(i).get(0)==i%4&&vertices.get(i).get(1)==i/4,"Invalid vertex projection");
   edges=tuples(b.get("edges"),24,"from","to",0,15);
   // V1 identity is literal and oriented: row-major horizontal IDs,
   // followed by row-major vertical IDs. An equivalent geometric permutation
   // is not the same input/replay identity.
   int horizontalCount=(rows+1)*columns,vertexColumns=columns+1;
   for(int id=0;id<edges.size();id++){
    boolean h=id<horizontalCount;
    int from=h?(id/columns)*vertexColumns+id%columns:id-horizontalCount;
    int to=from+(h?1:vertexColumns);
    List<Integer> e=edges.get(id);
    require(e.get(0)==from&&e.get(1)==to,"Literal edge identity mismatch");
   }
   List<?> raw=array(b.get("cells"),9,9);ArrayList<List<Integer>> cellList=new ArrayList<List<Integer>>();
   for(int i=0;i<9;i++){Map<?,?> item=object(raw.get(i));keys(item,"id","edges");require(integer(item.get("id"),0,8)==i,"Cell ID mismatch");List<Integer> sides=ints(item.get("edges"),4,4,0,23,false,true);int row=i/columns,col=i%columns;
    require(at(sides.get(0),true,row,col)&&at(sides.get(1),false,row,col+1)&&at(sides.get(2),true,row+1,col)&&at(sides.get(3),false,row,col),"Cell side projection mismatch");cellList.add(sides);}
   cells=Collections.unmodifiableList(cellList);
   clues=ints(b.get("clues"),9,9,0,4,true,false);
   fixed=ints(b.get("fixed"),24,24,0,2,false,false);marks=ints(b.get("marks"),24,24,0,2,false,false);
   editableEdgeIDs=ints(b.get("editableEdgeIDs"),0,24,0,23,false,true);
   clueConflicts=ints(b.get("clueConflicts"),0,9,0,8,false,true);vertexConflicts=ints(b.get("vertexConflicts"),0,16,0,15,false,true);
   solved=bool(b.get("solved"));canUndo=bool(b.get("canUndo"));
   for(int id:clueConflicts)require(clues.get(id)!=null,"Conflict references missing clue");
   ArrayList<Integer> expectedEditable=new ArrayList<Integer>();
   for(int i=0;i<24;i++){
    if(fixed.get(i)!=UNSET)require(fixed.get(i).equals(marks.get(i)),"Fixed projection mismatch");
    else if(!solved&&record.history.size()<MAX_HISTORY)expectedEditable.add(i);
   }
   require(editableEdgeIDs.equals(expectedEditable),"Incomplete or reordered editable projection");
   require(canUndo==!record.history.isEmpty(),"Undo/history mismatch");
  }
  public boolean samePuzzle(Board other){
   return other!=null&&record.identity.equals(other.record.identity)&&rows==other.rows&&columns==other.columns&&vertices.equals(other.vertices)&&edges.equals(other.edges)&&cells.equals(other.cells)&&clues.equals(other.clues)&&fixed.equals(other.fixed);
  }
  private boolean at(int id,boolean h,int row,int col){return horizontal(id)==h&&edgeRow(id)==row&&edgeColumn(id)==col;}
  public boolean horizontal(int id){List<Integer> e=edges.get(id);return vertices.get(e.get(0)).get(1).equals(vertices.get(e.get(1)).get(1));}
  public int edgeRow(int id){List<Integer> e=edges.get(id);return Math.min(vertices.get(e.get(0)).get(1),vertices.get(e.get(1)).get(1));}
  public int edgeColumn(int id){List<Integer> e=edges.get(id);return Math.min(vertices.get(e.get(0)).get(0),vertices.get(e.get(1)).get(0));}
 }
 public static final class WireError extends IllegalArgumentException {
  private static final long serialVersionUID=1L;
  public final String code;
  private WireError(String code){super(code);this.code=code;}
 }
 public void checkCapabilities(){
  Map<?,?> r=send("{\"schemaVersion\":1,\"family\":\"clueLoopFence\",\"operation\":\"capabilities\"}");
  keys(r,"schemaVersion","family","recipeVersion","supportedDifficulties","rows","columns","markEncoding","maximumHistoryActions","maximumRequestBytes","maximumResponseBytes");header(r);
  require(array(r.get("supportedDifficulties"),2,2).equals(Arrays.asList("beginner","easy")),"Difficulty mismatch");
  integer(r.get("rows"),3,3);integer(r.get("columns"),3,3);integer(r.get("maximumHistoryActions"),MAX_HISTORY,MAX_HISTORY);integer(r.get("maximumRequestBytes"),MAX_REQUEST,MAX_REQUEST);integer(r.get("maximumResponseBytes"),MAX_RESPONSE,MAX_RESPONSE);
  Map<?,?> m=object(r.get("markEncoding"));keys(m,"unset","excluded","selected");integer(m.get("unset"),0,0);integer(m.get("excluded"),1,1);integer(m.get("selected"),2,2);
 }
 public Board generate(Identity identity){return request("generate",new Record(identity,Collections.<Action>emptyList()),null);}
 public Board open(Record record){return request("open",record,null);}
 public Board mark(Record record,Action action){return request("mark",record,Objects.requireNonNull(action));}
 public Board undo(Record record){return request("undo",record,null);}
 public Board restart(Record record){return request("restart",record,null);}
 private Board request(String operation,Record record,Action action){
  Objects.requireNonNull(record);
  StringBuilder q=new StringBuilder("{\"schemaVersion\":1,\"family\":\"clueLoopFence\",\"operation\":\"").append(operation).append("\",\"recipeVersion\":1,\"difficulty\":").append(JigsawJson.quoteString(record.identity.difficulty)).append(",\"seed\":").append(JigsawJson.quoteString(record.identity.seed));
  if(!"generate".equals(operation)){q.append(",\"history\":[");boolean first=true;for(Action h:record.history){if(!first)q.append(',');append(q,h);first=false;}q.append(']');}
  if(action!=null){q.append(",\"input\":");append(q,action);}q.append('}');
  Map<?,?> r=send(q.toString());keys(r,"schemaVersion","family","recipeVersion","difficulty","seed","history","board");header(r);
  Identity identity=new Identity(string(r.get("difficulty")),string(r.get("seed")));require(record.identity.equals(identity),"Replay identity changed");
  List<Action> accepted=new ArrayList<Action>();
  for(Object item:array(r.get("history"),0,MAX_HISTORY)){List<?> tuple=array(item,2,2);accepted.add(new Action(integer(tuple.get(0),0,23),integer(tuple.get(1),0,2)));}
  ArrayList<Action> expected=new ArrayList<Action>(record.history);
  switch(operation){
   case "mark":expected.add(action);break;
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
 private static void header(Map<?,?> r){require("clueLoopFence".equals(r.get("family")),"Wrong family");integer(r.get("recipeVersion"),1,1);}
 private static void append(StringBuilder b,Action a){b.append('[').append(a.edge).append(',').append(a.mark).append(']');}
 private static List<List<Integer>> tuples(Object value,int size,String a,String b,int min,int max){
  List<?> raw=array(value,size,size);ArrayList<List<Integer>> out=new ArrayList<List<Integer>>();
  for(int i=0;i<size;i++){Map<?,?> m=object(raw.get(i));keys(m,"id",a,b);require(integer(m.get("id"),0,size-1)==i,"Projection ID mismatch");out.add(Collections.unmodifiableList(Arrays.asList(integer(m.get(a),min,max),integer(m.get(b),min,max))));}
  return Collections.unmodifiableList(out);
 }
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
