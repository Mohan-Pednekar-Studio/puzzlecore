// Dependency-free DOM renderer of the literal engine projection only.
const SVG='http://www.w3.org/2000/svg';
const el=(doc,tag,text)=>{const n=doc.createElement(tag);if(text!==undefined)n.textContent=text;return n;};
const set=(n,attrs)=>{for(const [k,v] of Object.entries(attrs))n.setAttribute(k,String(v));return n;};
const svg=(doc,tag,attrs)=>set(doc.createElementNS(SVG,tag),attrs);
const markName=['Unmarked','Excluded','Selected'], markGlyph=['○','×','●'];
const direction={ArrowUp:'up',ArrowDown:'down',ArrowLeft:'left',ArrowRight:'right'};
function centre(board,edge){
  const a=board.vertices[edge.from],b=board.vertices[edge.to];
  return [(a.x+b.x)/2,(a.y+b.y)/2];
}
function edgeLabel(board,id){
  const e=board.edges[id],a=board.vertices[e.from],b=board.vertices[e.to];
  return (a.y===b.y?'Horizontal':'Vertical')+' edge, row '+(a.y+1)+', column '+(a.x+1)+
    ': '+markName[board.marks[id]]+(board.fixed[id]!==0?', fixed':'');
}
function boardDescription(board){
  const clues=board.cells.filter(c=>board.clues[c.id]!==null).map(c=>
    'Row '+(Math.floor(c.id/board.columns)+1)+', column '+(c.id%board.columns+1)+
    ': '+board.clues[c.id]+(board.clueConflicts.includes(c.id)?' conflict':''));
  const junctions=board.vertexConflicts.map(id=>board.vertices[id]).map(v=>'Conflicting junction row '+(v.y+1)+', column '+(v.x+1));
  return ['Clue loop board',...clues,...junctions].join('. ');
}
const messages={moveUnavailable:'That move is unavailable.',busy:'Please wait for the current move.',
  commitRejected:'Your progress changed elsewhere. This move was not saved. Reload before continuing.',
  commitUnknown:'Save outcome unknown. Reload authoritative progress before continuing.',
  reloadRequired:'Reload authoritative progress before continuing.'};

/** Confirmation is a UI preflight, never a fabricated CAS receipt.
 * Cancellation, destroyed mounts and old observations (including history ABA)
 * cannot request a restart. The mount serializes normal visible actions. */
export async function confirmClueLoopRestart({controller,confirm,isCurrent}){
  const current=controller.current,version=controller.observationVersion;
  if(!isCurrent()||controller.reloadReason||!current?.board.canUndo)return null;
  let approved;
  try{approved=await confirm(current);}catch{return null;}
  if(approved!==true||!isCurrent()||controller.reloadReason||
     controller.observationVersion!==version)return null;
  return controller.restart();
}
export function mountClueLoop({root,controller,confirmRestart}){
  if(!root?.ownerDocument||!controller)throw new TypeError('Root and controller are required.');
  const doc=root.ownerDocument;
  if(confirmRestart!==undefined&&typeof confirmRestart!=='function')throw new TypeError('confirmRestart must be a function.');
  const confirm=confirmRestart??(()=>doc.defaultView?.confirm('Restart this puzzle? Your progress on this puzzle will be cleared.')===true);
  const host=set(el(doc,'section'),{'aria-label':'Clue Loop',class:'pc-loop','aria-busy':'true'});
  const heading=el(doc,'h2','Connect a single loop');
  const instructions=el(doc,'p','Choose an edge, then select, exclude or clear it. Satisfy the visible clues.');
  const live=set(el(doc,'p','Preparing puzzle…'),{role:'status','aria-live':'polite','aria-atomic':'true',tabindex:'-1'});
  const content=el(doc,'div');host.append(heading,instructions,live,content);root.append(host);
  let current=null,pending=false,removed=false;
  function button(label,key,text,action,disabled=false){
    const b=set(el(doc,'button',text),{type:'button','aria-label':label,'data-pc-loop-focus':key});
    b.disabled=disabled;b.addEventListener('click',()=>void perform(action,key));return b;
  }
  function focus(key){
    if(removed)return;
    const controls=Array.from(content.querySelectorAll('button'));
    const visible=b=>!b.disabled&&b.getClientRects().length!==0;
    const target=controls.find(b=>b.dataset.pcLoopFocus===key&&visible(b))??
      controls.find(b=>b.dataset.pcLoopFocus==='edge-'+current?.focusedEdgeID&&visible(b))??
      controls.find(visible);
    (target??live).focus({preventScroll:true});
  }
  function render(){
    if(removed||!current)return;
    const {board,focusedEdgeID:id}=current;
    heading.textContent=board.solved?'Loop complete':'Connect a single loop';
    const boardHost=set(el(doc,'div'),{class:'pc-loop-board'});
    const drawing=svg(doc,'svg',{viewBox:'-0.25 -0.25 3.5 3.5',class:'pc-loop-drawing',
      role:'img','aria-label':boardDescription(board),focusable:'false'});
    for(const edge of board.edges){
      const a=board.vertices[edge.from],b=board.vertices[edge.to],m=board.marks[edge.id];
      drawing.append(svg(doc,'line',{x1:a.x,y1:a.y,x2:b.x,y2:b.y,'data-mark':m,class:'pc-loop-line'}));
    }
    for(const v of board.vertices){
      drawing.append(svg(doc,'circle',{cx:v.x,cy:v.y,r:0.04,
        class:'pc-loop-vertex'+(board.vertexConflicts.includes(v.id)?' pc-loop-conflict':'')}));
      if(board.vertexConflicts.includes(v.id))drawing.append(svg(doc,'circle',{cx:v.x,cy:v.y,r:0.1,class:'pc-loop-conflict-ring'}));
    }
    for(const c of board.cells){
      if(board.clues[c.id]===null)continue;
      const text=svg(doc,'text',{x:c.id%board.columns+0.5,y:Math.floor(c.id/board.columns)+0.5,
        class:'pc-loop-clue'+(board.clueConflicts.includes(c.id)?' pc-loop-clue-conflict':'')});
      text.textContent=String(board.clues[c.id])+(board.clueConflicts.includes(c.id)?'!':'');
      drawing.append(text);
    }
    const direct=set(el(doc,'div'),{class:'pc-loop-direct',role:'group','aria-label':'Board edges'});
    for(const edge of board.edges){
      const [x,y]=centre(board,edge),m=board.marks[edge.id];
      const marker=svg(doc,'text',{x,y,class:'pc-loop-compact-mark'+(edge.id===id?' pc-loop-focused':'')});
      marker.textContent=markGlyph[m]+(board.fixed[edge.id]!==0?'🔒':'');
      if(edge.id===id)drawing.append(svg(doc,'circle',{cx:x,cy:y,r:0.14,class:'pc-loop-focus-ring pc-loop-compact-mark'}));
      drawing.append(marker);
      const control=button(edgeLabel(board,edge.id),'edge-'+edge.id,
        markGlyph[m]+(board.fixed[edge.id]!==0?'🔒':''),()=>controller.focus(edge.id));
      control.className='pc-loop-edge';
      control.style.left=(x+0.25)/3.5*100+'%';control.style.top=(y+0.25)/3.5*100+'%';
      control.dataset.mark=String(m);
      control.setAttribute('aria-pressed',String(edge.id===id));
      control.addEventListener('keydown',event=>{
        if(!direction[event.key]||pending||event.altKey||event.ctrlKey||event.metaKey||event.shiftKey)return;
        event.preventDefault();
        // The focused visible edge is the origin of keyboard navigation.
        void perform(()=>{controller.focus(edge.id);return controller.move(direction[event.key]);},'edge-keyboard');
      });
      direct.append(control);
    }
    boardHost.append(drawing,direct);
    const navigation=set(el(doc,'div'),{class:'pc-loop-controls',role:'group','aria-label':'Choose edge'});
    navigation.append(button('Previous edge','prev','Previous',()=>controller.step(-1),id===0),
      button('Next edge','next','Next',()=>controller.step(1),id===board.edges.length-1));
    const currentLabel=set(el(doc,'p',edgeLabel(board,id)),{class:'pc-loop-current'});
    const markControls=set(el(doc,'div'),{class:'pc-loop-controls',role:'group','aria-label':'Mark edge'});
    const canMark=!controller.reloadReason&&board.editableEdgeIDs.includes(id);
    for(const [value,label,glyph] of [[2,'Select','●'],[1,'Exclude','×'],[0,'Clear','○']]){
      markControls.append(button(label,'mark-'+value,glyph+' '+label,()=>controller.mark(value),!canMark||board.marks[id]===value));
    }
    const history=set(el(doc,'div'),{class:'pc-loop-controls',role:'group','aria-label':'History'});
    history.append(button('Undo','undo','Undo',()=>controller.undo(),!!controller.reloadReason||!board.canUndo),
      button('Restart','restart','Restart',()=>confirmClueLoopRestart({controller,confirm,isCurrent:()=>!removed}),!!controller.reloadReason||!board.canUndo));
    content.replaceChildren(boardHost,currentLabel,navigation,markControls,history);
  }
  async function perform(action,source){
    if(pending||removed)return;
    pending=true;host.setAttribute('aria-busy','true');
    try{
      const next=await action();
      if(removed)return;
      if(next===null){live.textContent='Restart cancelled.';return;}
      current=next;render();
      live.textContent=messages[controller.reloadReason]??(current.board.solved?'Loop complete.':edgeLabel(current.board,current.focusedEdgeID));
    }catch(error){
      if(controller.reloadReason&&current)render();
      live.textContent=messages[controller.reloadReason??error?.code]??'Puzzle unavailable. No new move was saved.';
    }finally{
      pending=false;host.setAttribute('aria-busy','false');
      if(source&&!removed)focus(source==='edge-keyboard'?'edge-'+current?.focusedEdgeID:source);
    }
  }
  const ready=perform(()=>controller.open(),null);
  return Object.freeze({ready,destroy(){removed=true;host.remove();}});
}
