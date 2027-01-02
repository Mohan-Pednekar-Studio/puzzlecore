package com.mohanpednekar.puzzlemechanics.clueloop.android;

import android.content.Context;
import android.view.Gravity;
import android.view.View;
import android.widget.Button;
import android.widget.GridLayout;
import android.widget.HorizontalScrollView;
import android.widget.LinearLayout;
import android.widget.RadioButton;
import android.widget.RadioGroup;
import android.widget.ScrollView;
import android.widget.TextView;
import com.mohanpednekar.puzzlemechanics.clueloop.ClueLoopClient;
import com.mohanpednekar.puzzlemechanics.clueloop.ClueLoopClient.Action;
import com.mohanpednekar.puzzlemechanics.clueloop.ClueLoopClient.Board;
import com.mohanpednekar.puzzlemechanics.clueloop.ClueLoopClient.Identity;
import com.mohanpednekar.puzzlemechanics.clueloop.ClueLoopController;
import java.util.Objects;
import java.util.concurrent.Executor;

/** Product-neutral native controls. Engine owns all input acceptance and outcomes. */
public final class ClueLoopView extends LinearLayout {
 public interface Labels {
  String text(String key);
  String edge(boolean horizontal,int row,int column,int mark,boolean fixed);
  String clue(int row,int column,Integer value,boolean conflict);
  String vertex(int row,int column,boolean conflict);
  String status(int clueConflicts,int vertexConflicts,boolean solved);
 }
 /** Consumers may substitute localized labels and confirmation UI. */
 public interface RestartConfirmation { void ask(Runnable confirmed,Runnable cancelled); }
 public static final class EnglishLabels implements Labels {
  @Override public String text(String key){
   switch(key){
    case "draw":return "Draw";
    case "exclude":return "Exclude";
    case "clear":return "Clear";
    case "undo":return "Undo";
    case "restart":return "Restart";
    case "reload":return "Reload";
    case "working":return "Working…";
    case "unavailable":return "Action unavailable";
    case "reloadRequired":return "Record changed. Reload to continue.";
    case "empty":return "No puzzle";
    default:throw new IllegalArgumentException("Unknown label");
   }
  }
  @Override public String edge(boolean h,int row,int col,int mark,boolean fixed){
   return (h?"Horizontal":"Vertical")+" edge, row "+row+", column "+col+", "+(mark==ClueLoopClient.DRAWN?"drawn":mark==ClueLoopClient.EXCLUDED?"excluded":"clear")+(fixed?", fixed":"");
  }
  @Override public String clue(int row,int col,Integer value,boolean conflict){return "Cell row "+row+", column "+col+", "+(value==null?"no clue":"clue "+value)+(conflict?", conflict":"");}
  @Override public String vertex(int row,int col,boolean conflict){return "Vertex row "+row+", column "+col+(conflict?", conflict":"");}
  @Override public String status(int clues,int vertices,boolean solved){return solved?"Solved":clues==0&&vertices==0?"No direct conflicts":clues+" clue conflicts, "+vertices+" junction conflicts";}
 }
 private interface Work { Board run() throws Exception; }
 private final ClueLoopController controller;
 private final Executor worker;
 private final Labels labels;
 private final RestartConfirmation confirmation;
 private final GridLayout grid;
 private final TextView status;
 private final Button[] edges=new Button[24];
 private final TextView[] cells=new TextView[9],vertices=new TextView[16];
 private final RadioGroup modes;
 private final Button undo,restart,reload;
 private Board displayed;
 private Identity requested;
 private int mark=ClueLoopClient.DRAWN;
 private boolean busy,reloadRequired=true,confirming;
 private long attachment;
 public ClueLoopView(Context context,ClueLoopController controller,Executor worker,Labels labels,RestartConfirmation confirmation){
  super(context);
  this.controller=Objects.requireNonNull(controller);this.worker=Objects.requireNonNull(worker);this.labels=Objects.requireNonNull(labels);this.confirmation=Objects.requireNonNull(confirmation);
  setOrientation(VERTICAL);
  ScrollView vertical=new ScrollView(context);vertical.setFillViewport(true);
  LinearLayout content=new LinearLayout(context);content.setOrientation(VERTICAL);
  vertical.addView(content,new ScrollView.LayoutParams(LayoutParams.MATCH_PARENT,LayoutParams.WRAP_CONTENT));
  addView(vertical,new LayoutParams(LayoutParams.MATCH_PARENT,0,1f));
  modes=new RadioGroup(context);modes.setOrientation(HORIZONTAL);
  RadioButton draw=mode(context,"draw",ClueLoopClient.DRAWN),exclude=mode(context,"exclude",ClueLoopClient.EXCLUDED),clear=mode(context,"clear",ClueLoopClient.UNSET);
  modes.addView(draw,new RadioGroup.LayoutParams(LayoutParams.WRAP_CONTENT,LayoutParams.WRAP_CONTENT));modes.addView(exclude,new RadioGroup.LayoutParams(LayoutParams.WRAP_CONTENT,LayoutParams.WRAP_CONTENT));modes.addView(clear,new RadioGroup.LayoutParams(LayoutParams.WRAP_CONTENT,LayoutParams.WRAP_CONTENT));modes.check(draw.getId());
  content.addView(scrollRow(context,modes),new LayoutParams(LayoutParams.MATCH_PARENT,LayoutParams.WRAP_CONTENT));
  LinearLayout actions=new LinearLayout(context);actions.setOrientation(HORIZONTAL);
  undo=button(context,"undo",()->{Board expected=displayed;run(()->controller.undo(expected));});
  restart=button(context,"restart",this::confirmRestart);
  reload=button(context,"reload",this::recover);
  for(Button b:new Button[]{undo,restart,reload})actions.addView(b,new LayoutParams(LayoutParams.WRAP_CONTENT,LayoutParams.WRAP_CONTENT));
  content.addView(scrollRow(context,actions),new LayoutParams(LayoutParams.MATCH_PARENT,LayoutParams.WRAP_CONTENT));
  status=new TextView(context);status.setAccessibilityLiveRegion(View.ACCESSIBILITY_LIVE_REGION_POLITE);
  content.addView(status,new LayoutParams(LayoutParams.MATCH_PARENT,LayoutParams.WRAP_CONTENT));
  HorizontalScrollView horizontal=new HorizontalScrollView(context);horizontal.setFillViewport(false);horizontal.setScrollbarFadingEnabled(false);
  grid=new GridLayout(context);grid.setRowCount(7);grid.setColumnCount(7);
  horizontal.addView(grid,new HorizontalScrollView.LayoutParams(LayoutParams.WRAP_CONTENT,LayoutParams.WRAP_CONTENT));
  content.addView(horizontal,new LayoutParams(LayoutParams.MATCH_PARENT,LayoutParams.WRAP_CONTENT));
  refreshControls();status.setText(labels.text("empty"));
 }
 private HorizontalScrollView scrollRow(Context c,View row){HorizontalScrollView h=new HorizontalScrollView(c);h.setScrollbarFadingEnabled(false);h.addView(row,new HorizontalScrollView.LayoutParams(LayoutParams.WRAP_CONTENT,LayoutParams.WRAP_CONTENT));return h;}
 private int dp(int value){return Math.round(value*getResources().getDisplayMetrics().density);}
 private RadioButton mode(Context c,String key,int value){
  RadioButton b=new RadioButton(c);b.setId(View.generateViewId());b.setText(labels.text(key));b.setMinHeight(dp(48));b.setMinWidth(dp(48));b.setOnClickListener(v->{if(!busy&&!confirming)mark=value;else restoreMode();});b.setTag(value);return b;
 }
 private void restoreMode(){for(int i=0;i<modes.getChildCount();i++){View b=modes.getChildAt(i);if(Integer.valueOf(mark).equals(b.getTag()))modes.check(b.getId());}}
 private Button button(Context c,String key,Runnable action){Button b=new Button(c);b.setText(labels.text(key));b.setMinHeight(dp(48));b.setMinWidth(dp(48));b.setOnClickListener(v->action.run());return b;}
 /** Call on UI thread. Does not replace a different existing puzzle. */
 public void openOrCreate(Identity identity){
  if(busy||confirming)return;
  requested=Objects.requireNonNull(identity);reloadRequired=true;grid.setVisibility(GONE);refreshControls();recover();
 }
 private void recover(){
  final Identity identity=requested;
  if(identity==null)return;
  run(()->{
   Board b=controller.reload();
   if(b==null)return controller.generate(identity);
   if(!identity.equals(b.record.identity))throw new IllegalStateException("Existing record belongs to another puzzle");
   return b;
  },true);
 }
 private void confirmRestart(){
  if(busy||confirming||reloadRequired||displayed==null)return;
  ClueLoopController.RestartTicket ticket=controller.captureRestartTicket(displayed);
  if(ticket==null){status.setText(labels.text("reloadRequired"));reloadRequired=true;refreshControls();return;}
  final long epoch=attachment;confirming=true;refreshControls();
  try{confirmation.ask(()->finishRestart(epoch,ticket,true),()->finishRestart(epoch,ticket,false));}
  catch(RuntimeException e){confirming=false;status.setText(labels.text("unavailable"));refreshControls();}
 }
 private void finishRestart(long epoch,ClueLoopController.RestartTicket ticket,boolean confirmed){
  if(epoch!=attachment||!confirming)return;confirming=false;refreshControls();
  if(confirmed)run(()->controller.restart(ticket,true));
 }
 private void run(Work work){run(work,false);}
 private void run(Work work,boolean reloadOnFailure){
  if(busy||confirming||requested==null)return;
  busy=true;long epoch=attachment;final Board previous=displayed;final View previousFocus=grid.getFocusedChild();refreshControls();status.setText(labels.text("working"));
  try {
   worker.execute(()->{
    Board next=null;String error=null;
    try{next=work.run();}catch(Exception e){error=labels.text("unavailable");}
    final boolean mustReload=controller.needsReload()||(error!=null&&(reloadOnFailure||controller.snapshot()!=previous));
    final Board result=next;final String failure=error;
    post(()->{
     if(epoch!=attachment)return;
     busy=false;reloadRequired=mustReload;
     if(failure==null){render(result);}
     else if(mustReload){grid.setVisibility(GONE);status.setText(labels.text("reloadRequired"));}
     else {status.setText(failure);}
     refreshControls();
     if(previousFocus!=null&&previousFocus.getParent()==grid&&previousFocus.isEnabled()&&!isInTouchMode())previousFocus.requestFocus();
    });
   });
  } catch(RuntimeException e){busy=false;status.setText(labels.text("unavailable"));refreshControls();}
 }
 @Override protected void onDetachedFromWindow(){
  super.onDetachedFromWindow();attachment++;busy=false;confirming=false;reloadRequired=true;
  grid.setVisibility(GONE);refreshControls();
 }
 @Override protected void onAttachedToWindow(){super.onAttachedToWindow();if(requested!=null&&reloadRequired)recover();}
 private void refreshControls(){
  boolean playable=displayed!=null&&!reloadRequired&&!busy&&!confirming;
  undo.setEnabled(playable&&displayed.canUndo);restart.setEnabled(playable);reload.setEnabled(!busy&&!confirming&&requested!=null);
  for(int i=0;i<modes.getChildCount();i++)modes.getChildAt(i).setEnabled(playable&&!displayed.solved);
  for(int i=0;i<edges.length;i++)if(edges[i]!=null)edges[i].setEnabled(playable&&displayed.editableEdgeIDs.contains(i));
 }
 private GridLayout.LayoutParams position(int row,int col){
  GridLayout.LayoutParams p=new GridLayout.LayoutParams(GridLayout.spec(row),GridLayout.spec(col));p.width=dp(48);p.height=dp(48);return p;
 }
 private TextView tile(){TextView t=new TextView(getContext());t.setGravity(Gravity.CENTER);t.setTextSize(20);t.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_YES);return t;}
 private void build(Board b){
  grid.removeAllViews();
  for(int i=0;i<cells.length;i++){cells[i]=tile();grid.addView(cells[i],position(2*(i/b.columns)+1,2*(i%b.columns)+1));}
  for(int i=0;i<vertices.length;i++){vertices[i]=tile();grid.addView(vertices[i],position(2*b.vertices.get(i).get(1),2*b.vertices.get(i).get(0)));}
  for(int i=0;i<edges.length;i++){
   final int id=i;Button button=new Button(getContext());button.setTextSize(20);button.setPadding(0,0,0,0);button.setMinWidth(dp(48));button.setMinHeight(dp(48));button.setFocusable(true);
   button.setOnClickListener(v->{if(!busy&&!confirming&&!reloadRequired&&displayed!=null&&displayed.editableEdgeIDs.contains(id)){Board expected=displayed;int chosen=mark;run(()->controller.mark(expected,new Action(id,chosen)));}});
   edges[i]=button;grid.addView(button,position(2*b.edgeRow(i)+(b.horizontal(i)?0:1),2*b.edgeColumn(i)+(b.horizontal(i)?1:0)));
  }
 }
 private void render(Board b){
  if(b==null){displayed=null;grid.setVisibility(GONE);status.setText(labels.text("empty"));return;}
  if(displayed==null||!displayed.samePuzzle(b))build(b);
  displayed=b;grid.setVisibility(VISIBLE);
  for(int i=0;i<cells.length;i++){Integer value=b.clues.get(i);boolean conflict=b.clueConflicts.contains(i);cells[i].setText((value==null?"":value.toString())+(conflict?"!":""));cells[i].setContentDescription(labels.clue(i/b.columns+1,i%b.columns+1,value,conflict));}
  for(int i=0;i<vertices.length;i++){boolean conflict=b.vertexConflicts.contains(i);vertices[i].setText(conflict?"!":"•");vertices[i].setContentDescription(labels.vertex(b.vertices.get(i).get(1)+1,b.vertices.get(i).get(0)+1,conflict));}
  for(int i=0;i<edges.length;i++){
   int value=b.marks.get(i);boolean fixed=b.fixed.get(i)!=ClueLoopClient.UNSET;
   edges[i].setText(value==ClueLoopClient.DRAWN?(b.horizontal(i)?"━":"┃"):value==ClueLoopClient.EXCLUDED?"×":"·");
   edges[i].setContentDescription(labels.edge(b.horizontal(i),b.edgeRow(i)+1,b.edgeColumn(i)+1,value,fixed));edges[i].setSelected(value==ClueLoopClient.DRAWN);
  }
  status.setText(labels.status(b.clueConflicts.size(),b.vertexConflicts.size(),b.solved));
 }
}
