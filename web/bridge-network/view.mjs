import {midpoint} from './controller.mjs';

const SVG='http://www.w3.org/2000/svg';
const el=(doc,tag,text)=>{const n=doc.createElement(tag);if(text!==undefined)n.textContent=text;return n;};
const set=(n,attrs)=>{for(const [k,v] of Object.entries(attrs))n.setAttribute(k,String(v));return n;};
const svg=(doc,tag,attrs)=>set(doc.createElementNS(SVG,tag),attrs);
const names=['Clear','Single','Double'], direction={ArrowUp:'up',ArrowDown:'down',ArrowLeft:'left',ArrowRight:'right'};
const side=5, controlSide=44, clueRadius=.16;
function edgeLabel(board,id){
  const e=board.edges[id],a=board.islands[e.from],b=board.islands[e.to],count=board.counts[id];
  return (a.row===b.row?'Horizontal':'Vertical')+' bridge, row '+(a.row+1)+', column '+(a.column+1)+
    ' to row '+(b.row+1)+', column '+(b.column+1)+': '+count+' '+(count===1?'bridge':'bridges');
}
function boardDescription(board){
  return ['Bridge network board',...board.islands.map(i=>'Island row '+(i.row+1)+', column '+(i.column+1)+
    ': '+i.clue+(board.islandConflicts.includes(i.id)?', too many bridges':''))].join('. ');
}
// Literal target geometry, not bridge legality. A candidate crossing may
// have coincident midpoints irrespective of screen size.
export function supportsDirectControls(board,width){
  if(!Number.isFinite(width)||width<controlSide||board.size!==side)return false;
  const pitch=width/side;
  const centers=board.edges.map(e=>midpoint(board,e.id).map(v=>(v+.5)*pitch));
  const clues=board.islands.map(i=>[(i.column+.5)*pitch,(i.row+.5)*pitch]);
  const separated=(a,b,d)=>Math.abs(a[0]-b[0])>=d||Math.abs(a[1]-b[1])>=d;
  for(let i=0;i<centers.length;i++){
    if(centers[i].some(p=>p<controlSide/2||p>width-controlSide/2)||
       clues.some(p=>!separated(centers[i],p,controlSide/2+clueRadius*pitch)))return false;
    for(let j=i+1;j<centers.length;j++)if(!separated(centers[i],centers[j],controlSide))return false;
  }
  return true;
}
const messages={moveUnavailable:'That move is unavailable.',busy:'Please wait for the current move.',
  commitRejected:'Your progress changed elsewhere. This move was not saved. Reload before continuing.',
  commitUnknown:'Save outcome unknown. Reload authoritative progress before continuing.',
  reloadRequired:'Reload authoritative progress before continuing.'};
/** Confirmation is a UI preflight, never a false CAS receipt. An old
 * dialog cannot restart a later observation (even if its history returns
 * to the same bytes), and a destroyed mount cannot emit a mutation. The
 * normal mount serializes this call with every other visible action. */
export async function confirmBridgeRestart({controller,confirm,isCurrent}){
  const current=controller.current,version=controller.observationVersion;
  if(!isCurrent()||controller.reloadReason||!current?.board.canUndo)return null;
  let approved;
  try{approved=await confirm(current);}catch{return null;}
  if(approved!==true||!isCurrent()||controller.reloadReason||
     controller.observationVersion!==version)return null;
  return controller.restart();
}
export function mountBridgeNetwork({root,controller,confirmRestart}){
  if(!root?.ownerDocument||!controller)throw new TypeError('Root and controller are required.');
  const doc=root.ownerDocument;
  if(confirmRestart!==undefined&&typeof confirmRestart!=='function')throw new TypeError('confirmRestart must be a function.');
  const confirm=confirmRestart??(()=>doc.defaultView?.confirm('Restart this puzzle? Your progress on this puzzle will be cleared.')===true);
  const host=set(el(doc,'section'),{'aria-label':'Bridge Network',class:'pc-bridge','aria-busy':'true'});
  const heading=el(doc,'h2','Connect every island');
  const instructions=el(doc,'p','Choose a bridge, then clear it or draw one or two. Connect every island and match the numbered clues.');
  const live=set(el(doc,'p','Preparing puzzle…'),{role:'status','aria-live':'polite','aria-atomic':'true',tabindex:'-1'});
  const content=el(doc,'div');host.append(heading,instructions,live,content);root.append(host);
  let current=null,pending=false,removed=false,observer=null;
  function button(label,key,text,action,disabled=false){
    const b=set(el(doc,'button',text),{type:'button','aria-label':label,'data-pc-bridge-focus':key});
    b.disabled=disabled;b.addEventListener('click',()=>void perform(action,key));return b;
  }
  function focus(key){
    if(removed)return;
    const controls=Array.from(content.querySelectorAll('button'));
    const visible=b=>!b.disabled&&b.getClientRects().length!==0;
    const target=controls.find(b=>b.dataset.pcBridgeFocus===key&&visible(b))??
      controls.find(b=>b.dataset.pcBridgeFocus==='edge-'+current?.focusedEdgeID&&visible(b))??
      controls.find(visible);
    (target??live).focus({preventScroll:true});
  }
  function drawLine(drawing,board,edge,offset,attrs){
    const a=board.islands[edge.from],b=board.islands[edge.to],horizontal=a.row===b.row;
    drawing.append(svg(doc,'line',{
      x1:a.column+(horizontal?clueRadius:offset),y1:a.row+(horizontal?offset:clueRadius),
      x2:b.column+(horizontal?-clueRadius:offset),y2:b.row+(horizontal?offset:-clueRadius),...attrs
    }));
  }
  function render(){
    if(removed||!current)return;
    observer?.disconnect();observer=null;
    const {board,focusedEdgeID:id}=current;
    heading.textContent=board.solved?'Network complete':'Connect every island';
    const boardHost=set(el(doc,'div'),{class:'pc-bridge-board'});
    const drawing=svg(doc,'svg',{viewBox:'-.5 -.5 5 5',class:'pc-bridge-drawing',
      role:'img','aria-label':boardDescription(board),focusable:'false'});
    drawLine(drawing,board,board.edges[id],0,{class:'pc-bridge-focus-line'});
    for(const edge of board.edges){
      const count=board.counts[edge.id];
      for(const offset of count===2?[-.04,.04]:[0])
        drawLine(drawing,board,edge,offset,{class:'pc-bridge-line','data-count':count});
    }
    const selected=board.edges[id];
    for(const i of board.islands){
      const conflict=board.islandConflicts.includes(i.id),endpoint=i.id===selected.from||i.id===selected.to;
      drawing.append(svg(doc,'circle',{cx:i.column,cy:i.row,r:clueRadius,
        class:'pc-bridge-island'+(conflict?' pc-bridge-conflict':'')+(endpoint?' pc-bridge-endpoint':'')}));
      const text=svg(doc,'text',{x:i.column,y:i.row,class:'pc-bridge-clue'+(conflict?' pc-bridge-clue-conflict':'')});
      text.textContent=String(i.clue);drawing.append(text);
      if(conflict){
        const warn=svg(doc,'text',{x:i.column+.14,y:i.row-.14,class:'pc-bridge-warning'});
        warn.textContent='!';drawing.append(warn);
      }
    }
    const direct=set(el(doc,'div'),{class:'pc-bridge-direct',role:'group','aria-label':'Board bridges'});
    let previousDirect=null;
    function refreshDirect(){
      if(removed||!boardHost.isConnected)return;
      const enabled=supportsDirectControls(board,boardHost.getBoundingClientRect().width);
      if(previousDirect===enabled)return;
      previousDirect=enabled;
      const wasFocused=direct.contains(doc.activeElement);
      direct.replaceChildren();
      if(enabled){
        for(const edge of board.edges){
          const [x,y]=midpoint(board,edge.id);
          const control=button(edgeLabel(board,edge.id),'edge-'+edge.id,String(board.counts[edge.id]),()=>controller.focus(edge.id));
          control.className='pc-bridge-edge';
          control.style.left=(x+.5)/side*100+'%';control.style.top=(y+.5)/side*100+'%';
          control.setAttribute('aria-pressed',String(edge.id===id));
          control.addEventListener('keydown',event=>{
            if(!direction[event.key]||pending||event.altKey||event.ctrlKey||event.metaKey||event.shiftKey)return;
            event.preventDefault();
            void perform(()=>{controller.focus(edge.id);return controller.move(direction[event.key]);},'edge-keyboard');
          });
          direct.append(control);
        }
      }
      // No invisible edge controls. Resize that removes focused direct
      // target transfers focus to ordinary visible sequential control.
      direct.hidden=!enabled;
      if(wasFocused&&!enabled)focus('next');
    }
    boardHost.append(drawing,direct);
    const navigation=set(el(doc,'div'),{class:'pc-bridge-controls',role:'group','aria-label':'Choose bridge'});
    navigation.append(button('Previous bridge','prev','Previous',()=>controller.step(-1),id===0),
      button('Next bridge','next','Next',()=>controller.step(1),id===board.edges.length-1));
    const currentLabel=set(el(doc,'p',edgeLabel(board,id)),{class:'pc-bridge-current'});
    const countControls=set(el(doc,'div'),{class:'pc-bridge-controls',role:'group','aria-label':'Bridge count'});
    for(const value of [0,1,2]){
      const b=button(names[value],'count-'+value,names[value],()=>controller.setCount(value),
        !!controller.reloadReason||!board.legalCounts[id].includes(value));
      b.setAttribute('aria-pressed',String(board.counts[id]===value));
      countControls.append(b);
    }
    const history=set(el(doc,'div'),{class:'pc-bridge-controls',role:'group','aria-label':'History'});
    history.append(button('Undo','undo','Undo',()=>controller.undo(),!!controller.reloadReason||!board.canUndo),
      button('Restart','restart','Restart',()=>confirmBridgeRestart({controller,confirm,isCurrent:()=>!removed}),!!controller.reloadReason||!board.canUndo));
    content.replaceChildren(boardHost,currentLabel,navigation,countControls,history);
    // Without responsive size observation, stay in the safe sequential mode.
    if(typeof doc.defaultView?.ResizeObserver==='function'){
      refreshDirect();
      observer=new doc.defaultView.ResizeObserver(refreshDirect);observer.observe(boardHost);
    }else direct.hidden=true;
  }
  async function perform(action,source){
    if(pending||removed)return;
    pending=true;host.setAttribute('aria-busy','true');
    try{
      const next=await action();
      if(next===null){live.textContent='Restart cancelled.';return;}
      if(removed)return;
      current=next;render();
      live.textContent=messages[controller.reloadReason]??(current.board.solved?'Network complete.':edgeLabel(current.board,current.focusedEdgeID));
    }catch(error){
      if(controller.reloadReason&&current)render();
      live.textContent=messages[controller.reloadReason??error?.code]??'Puzzle unavailable. No new move was saved.';
    }finally{
      pending=false;host.setAttribute('aria-busy','false');
      if(source&&!removed)focus(source==='edge-keyboard'?'edge-'+current?.focusedEdgeID:source);
    }
  }
  const ready=perform(()=>controller.open(),null);
  return Object.freeze({ready,destroy(){removed=true;observer?.disconnect();host.remove();}});
}
