package com.mohanpednekar.puzzlemechanics.bridgenetwork.android;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.view.View;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import com.mohanpednekar.puzzlemechanics.bridgenetwork.BridgeNetworkClient.Action;
import com.mohanpednekar.puzzlemechanics.bridgenetwork.BridgeNetworkClient.Board;
import com.mohanpednekar.puzzlemechanics.bridgenetwork.BridgeNetworkClient.Edge;
import com.mohanpednekar.puzzlemechanics.bridgenetwork.BridgeNetworkClient.Island;
import com.mohanpednekar.puzzlemechanics.bridgenetwork.BridgeNetworkClient.Identity;
import com.mohanpednekar.puzzlemechanics.bridgenetwork.BridgeNetworkController;
import com.mohanpednekar.puzzlemechanics.bridgenetwork.BridgeNetworkWorkGate;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.Objects;
import java.util.concurrent.Executor;

/** Compact neutral Android view. All accepted moves and outcomes come from the Swift engine. */
public final class BridgeNetworkView extends LinearLayout {
 public interface Labels {
  String text(String key);
  String island(int row,int column,int clue,boolean conflict);
  String edge(Island from,Island to,int count,int ordinal,int total);
  String status(int conflicts,boolean solved);
 }
 public interface RestartConfirmation {void ask(Runnable confirmed,Runnable cancelled);}
 public static final class Palette {
  public final int background,ink,muted,accent,conflict;
  public Palette(int background,int ink,int muted,int accent,int conflict){this.background=background;this.ink=ink;this.muted=muted;this.accent=accent;this.conflict=conflict;}
 }
 public static final class EnglishLabels implements Labels {
  @Override public String text(String key){
   switch(key){
    case "previous":return "Previous bridge";case "next":return "Next bridge";
    case "none":return "0 · Clear";case "single":return "1 · Single";case "double":return "2 · Double";
    case "undo":return "Undo";case "restart":return "Restart";case "reload":return "Reload";
    case "working":return "Working…";case "unavailable":return "Action unavailable";
    case "reloadRequired":return "Progress not confirmed. Reload to continue.";
    case "empty":return "No puzzle";
    default:throw new IllegalArgumentException("Unknown label");
   }
  }
  @Override public String island(int row,int col,int clue,boolean conflict){return "Island row "+row+", column "+col+", clue "+clue+(conflict?", overfilled":"");}
  @Override public String edge(Island from,Island to,int count,int ordinal,int total){
   return "Bridge "+ordinal+" of "+total+": row "+(from.row+1)+", column "+(from.column+1)+" to row "+(to.row+1)+", column "+(to.column+1)+", "+count+(count==1?" connection":" connections");
  }
  @Override public String status(int conflicts,boolean solved){return solved?"Solved":conflicts==0?"No overfilled islands":conflicts+" overfilled island"+(conflicts==1?"":"s");}
 }
 private interface Work {Board run()throws Exception;}
 private final BridgeNetworkController controller;
 private final Executor worker;
 private final Labels labels;
 private final RestartConfirmation confirmation;
 private final BoardPicture picture;
 private final TextView status,edgeLabel,islandLabels;
 private final Button previous,next,undo,restart,reload;
 private final Button[] counts=new Button[3];
 private Board displayed;
 private Identity requested;
 private int selected;
 private final BridgeNetworkWorkGate gate=new BridgeNetworkWorkGate();
 private boolean reloadRequired=true;
 public BridgeNetworkView(Context context,BridgeNetworkController controller,Executor worker,Labels labels,Palette palette,RestartConfirmation confirmation){
  super(context);this.controller=Objects.requireNonNull(controller);this.worker=Objects.requireNonNull(worker);this.labels=Objects.requireNonNull(labels);this.confirmation=Objects.requireNonNull(confirmation);
  setOrientation(VERTICAL);
  ScrollView scroll=new ScrollView(context);scroll.setFillViewport(true);
  LinearLayout content=new LinearLayout(context);content.setOrientation(VERTICAL);
  scroll.addView(content,new ScrollView.LayoutParams(LayoutParams.MATCH_PARENT,LayoutParams.WRAP_CONTENT));
  addView(scroll,new LayoutParams(LayoutParams.MATCH_PARENT,0,1f));
  status=new TextView(context);status.setAccessibilityLiveRegion(View.ACCESSIBILITY_LIVE_REGION_POLITE);content.addView(status);
  // The geometry is a noninteractive overview (no crossing hitbox ambiguity).
  // All playable candidates are reached through normal explicit focus controls.
  picture=new BoardPicture(context,Objects.requireNonNull(palette));content.addView(picture,new LayoutParams(LayoutParams.MATCH_PARENT,dp(240)));
  edgeLabel=new TextView(context);edgeLabel.setAccessibilityLiveRegion(View.ACCESSIBILITY_LIVE_REGION_POLITE);content.addView(edgeLabel);
  previous=button(context,"previous",()->moveFocus(-1));next=button(context,"next",()->moveFocus(1));
  row(content,previous,next);
  counts[0]=button(context,"none",()->setCount(0));counts[1]=button(context,"single",()->setCount(1));counts[2]=button(context,"double",()->setCount(2));
  // Vertical count controls fit compact/narrow or enlarged-text viewports
  // without clipped labels, each an explicit 48dp minimum touch target.
  for(Button b:counts)content.addView(b,new LayoutParams(LayoutParams.MATCH_PARENT,LayoutParams.WRAP_CONTENT));
  undo=button(context,"undo",()->{Board expected=displayed;if(expected!=null)run(()->controller.undo(expected));});
  restart=button(context,"restart",this::confirmRestart);reload=button(context,"reload",this::recover);
  for(Button b:new Button[]{undo,restart,reload})content.addView(b,new LayoutParams(LayoutParams.MATCH_PARENT,LayoutParams.WRAP_CONTENT));
  islandLabels=new TextView(context);islandLabels.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_YES);content.addView(islandLabels);
  picture.setVisibility(GONE);edgeLabel.setVisibility(GONE);islandLabels.setVisibility(GONE);
  status.setText(labels.text("empty"));refreshControls();
 }
 private int dp(int value){return Math.round(value*getResources().getDisplayMetrics().density);}
 private Button button(Context c,String key,Runnable action){
  Button b=new Button(c);b.setText(labels.text(key));b.setMinHeight(dp(48));b.setMinWidth(dp(48));b.setOnClickListener(v->action.run());return b;
 }
 private void row(LinearLayout content,Button a,Button b){
  LinearLayout layout=new LinearLayout(getContext());layout.setOrientation(VERTICAL);
  for(Button button:new Button[]{a,b})layout.addView(button,new LayoutParams(LayoutParams.MATCH_PARENT,LayoutParams.WRAP_CONTENT));
  content.addView(layout,new LayoutParams(LayoutParams.MATCH_PARENT,LayoutParams.WRAP_CONTENT));
 }
 /** UI thread. The requested puzzle identity cannot overwrite a different stored record. */
 public void openOrCreate(Identity identity){
  if(gate.isConfirming()||gate.hasOutstanding())return;
  requested=Objects.requireNonNull(identity);reloadRequired=true;hideBoard();refreshControls();recover();
 }
 private void hideBoard(){picture.setVisibility(GONE);edgeLabel.setVisibility(GONE);islandLabels.setVisibility(GONE);}
 private void recover(){
  final Identity identity=requested;if(identity==null)return;
  run(()->{
   Board b=controller.reload();
   if(b==null)return controller.generate(identity);
   if(!identity.equals(b.record.identity))throw new IllegalStateException("Record belongs to another puzzle");
   return b;
  },true);
 }
 private void moveFocus(int delta){
  if(!playable())return;
  int nextId=selected+delta;if(nextId<0||nextId>=displayed.edges.size())return;
  selected=nextId;showFocus();refreshControls();
 }
 private void setCount(int count){
  if(!playable()||!displayed.legalCounts.get(selected).contains(count))return;
  final Board expected=displayed;final Action action=new Action(selected,count);
  run(()->controller.setCount(expected,action));
 }
 private boolean playable(){return displayed!=null&&!reloadRequired&&gate.canStart();}
 private void confirmRestart(){
  if(!playable()||!displayed.canUndo)return;
  BridgeNetworkController.RestartTicket ticket=controller.captureRestartTicket(displayed);
  if(ticket==null){reloadRequired=true;hideBoard();status.setText(labels.text("reloadRequired"));refreshControls();return;}
  final BridgeNetworkWorkGate.Confirmation active=gate.beginConfirmation();
  if(active==null)return;refreshControls();
  try{confirmation.ask(()->post(()->finishRestart(active,ticket,true)),()->post(()->finishRestart(active,ticket,false)));}
  catch(RuntimeException e){
   if(gate.completeConfirmation(active)){status.setText(labels.text("unavailable"));refreshControls();}
  }
 }
 private void finishRestart(BridgeNetworkWorkGate.Confirmation active,BridgeNetworkController.RestartTicket ticket,boolean accepted){
  if(!gate.completeConfirmation(active))return;refreshControls();
  if(accepted)run(()->controller.restart(ticket,true));
 }
 private void run(Work work){run(work,false);}
 private void run(Work work,boolean reloadOnFailure){
  if(gate.isConfirming()||requested==null)return;
  final BridgeNetworkWorkGate.Ticket ticket=gate.begin();
  if(ticket==null)return; // Detached or previous request still outstanding.
  final Board prior=displayed;refreshControls();status.setText(labels.text("working"));
  final AtomicInteger submission=new AtomicInteger(0);
  try{worker.execute(()->{
   if(!submission.compareAndSet(0,1))return; // Executor rejection already fenced this queued task.
   Board nextBoard=null;String error=null;
   try{nextBoard=work.run();}catch(Exception|LinkageError e){error=labels.text("unavailable");}
   final boolean mustReload=controller.needsReload()||(error!=null&&(reloadOnFailure||controller.snapshot()!=prior));
   final Board result=nextBoard;final String failure=error;
   post(()->{
    BridgeNetworkWorkGate.Completion completion=gate.complete(ticket);
    if(completion==BridgeNetworkWorkGate.Completion.IGNORED)return;
    if(completion!=BridgeNetworkWorkGate.Completion.CURRENT){
     reloadRequired=true;hideBoard();refreshControls();
     if(completion==BridgeNetworkWorkGate.Completion.STALE_ATTACHED)recover();
     return;
    }
    reloadRequired=mustReload;
    if(failure==null)render(result);
    else if(mustReload){hideBoard();status.setText(labels.text("reloadRequired"));}
    else status.setText(failure);
    refreshControls();
   });
  });}catch(RuntimeException e){
   // A misbehaving executor may throw after starting a task; only release a
   // submission that we actually prevented from entering the controller.
   if(submission.compareAndSet(0,2)){
    gate.complete(ticket);status.setText(labels.text("unavailable"));refreshControls();
   }
  }
 }
 @Override protected void onDetachedFromWindow(){
  super.onDetachedFromWindow();gate.detach();reloadRequired=true;hideBoard();refreshControls();
 }
 @Override protected void onAttachedToWindow(){
  super.onAttachedToWindow();gate.attach();refreshControls();
  // If an old task remains outstanding, its UI completion will request
  // authoritative recovery once. Never race it through a new executor task.
  if(requested!=null&&reloadRequired&&gate.canStart())recover();
 }
 private void refreshControls(){
  boolean play=playable();
  previous.setEnabled(play&&selected>0);next.setEnabled(play&&selected+1<displayed.edges.size());
  for(int i=0;i<counts.length;i++){counts[i].setEnabled(play&&displayed.legalCounts.get(selected).contains(i));counts[i].setSelected(play&&displayed.counts.get(selected)==i);}
  undo.setEnabled(play&&displayed.canUndo);restart.setEnabled(play&&displayed.canUndo);reload.setEnabled(gate.canStart()&&requested!=null);
 }
 private void render(Board b){
  if(b==null){displayed=null;hideBoard();status.setText(labels.text("empty"));return;}
  if(displayed==null||!displayed.samePuzzle(b))selected=0;
  displayed=b;picture.setVisibility(VISIBLE);edgeLabel.setVisibility(VISIBLE);islandLabels.setVisibility(VISIBLE);
  StringBuilder info=new StringBuilder();
  for(Island island:b.islands){if(info.length()>0)info.append('\n');info.append(labels.island(island.row+1,island.column+1,island.clue,b.islandConflicts.contains(island.id)));}
  islandLabels.setText(info.toString());showFocus();status.setText(labels.status(b.islandConflicts.size(),b.solved));
 }
 private void showFocus(){
  Edge edge=displayed.edges.get(selected);
  edgeLabel.setText(labels.edge(displayed.islands.get(edge.from),displayed.islands.get(edge.to),displayed.counts.get(selected),selected+1,displayed.edges.size()));
  picture.show(displayed,selected);
 }
 private static final class BoardPicture extends View {
  private final Paint paint=new Paint(Paint.ANTI_ALIAS_FLAG);
  private final Palette palette;private Board board;private int selected;
  BoardPicture(Context context,Palette palette){super(context);this.palette=palette;setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);}
  void show(Board board,int selected){this.board=board;this.selected=selected;invalidate();}
  @Override protected void onDraw(Canvas canvas){
   super.onDraw(canvas);canvas.drawColor(palette.background);if(board==null)return;
   float scale=Math.min(getWidth(),getHeight())/5.5f,originX=(getWidth()-4*scale)/2,originY=(getHeight()-4*scale)/2;
   // Draw zero-count candidates thin, positive counts as distinct parallel
   // strokes, and selected candidate in accent. Nothing here admits inputs.
   paint.setStyle(Paint.Style.STROKE);paint.setStrokeCap(Paint.Cap.ROUND);
   for(Edge edge:board.edges){
    Island a=board.islands.get(edge.from),b=board.islands.get(edge.to);
    int count=board.counts.get(edge.id);float x1=originX+a.column*scale,y1=originY+a.row*scale,x2=originX+b.column*scale,y2=originY+b.row*scale;
    paint.setColor(edge.id==selected?palette.accent:count==0?palette.muted:palette.ink);
    paint.setStrokeWidth(scale*(count==0?(edge.id==selected?.08f:.035f):.075f));
    if(count!=2)canvas.drawLine(x1,y1,x2,y2,paint);
    else{float dx=board.horizontal(edge.id)?0:scale*.085f,dy=board.horizontal(edge.id)?scale*.085f:0;
     canvas.drawLine(x1-dx,y1-dy,x2-dx,y2-dy,paint);canvas.drawLine(x1+dx,y1+dy,x2+dx,y2+dy,paint);}
   }
   for(Island island:board.islands){
    float x=originX+island.column*scale,y=originY+island.row*scale,r=scale*.31f;
    paint.setStyle(Paint.Style.FILL);paint.setColor(palette.background);canvas.drawCircle(x,y,r,paint);
    paint.setStyle(Paint.Style.STROKE);paint.setStrokeWidth(scale*.055f);paint.setColor(board.islandConflicts.contains(island.id)?palette.conflict:palette.ink);canvas.drawCircle(x,y,r,paint);
    paint.setStyle(Paint.Style.FILL);paint.setTextAlign(Paint.Align.CENTER);paint.setTextSize(scale*.37f);
    canvas.drawText(Integer.toString(island.clue),x,y-(paint.ascent()+paint.descent())/2,paint);
   }
  }
 }
}
