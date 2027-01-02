// Shared local-practice controller. The actual Swift/WASM worker is injected;
// the browser validates the response envelope and literal projection only.
const family = 'clueLoopFence', schemaVersion = 1, maxHistory = 4096;
const requestLimit = 32768, responseLimit = 65536;
const encoder = new TextEncoder(), clone = structuredClone;
const equal = (a,b) => JSON.stringify(a) === JSON.stringify(b);
const integer = (v,min,max) => Number.isSafeInteger(v) && v >= min && v <= max;
const keys = (v,expected) => v && typeof v === 'object' && !Array.isArray(v) &&
  Object.keys(v).length === expected.length && expected.every(k => Object.hasOwn(v,k));
const mark = v => integer(v,0,2);
const dense = v => Array.isArray(v) && Array.from({length:v.length},(_,i)=>Object.hasOwn(v,i)).every(Boolean);
const sequence = (v,n,predicate) => dense(v) && v.length === n && v.every(predicate);
const ids = (v,n) => Array.isArray(v) && v.every(i => integer(i,0,n-1)) &&
  new Set(v).size === v.length;
const seed = v => typeof v === 'string' && /^(0|[1-9][0-9]{0,19})$/.test(v) &&
  BigInt(v) <= 18446744073709551615n;
const validHistory = v => Array.isArray(v) && v.length <= maxHistory && dense(v) &&
  v.every(pair => sequence(pair,2,(x,i) => i===0 ? integer(x,0,23) : mark(x)));

export class ClueLoopUnavailable extends Error {
  constructor(code) { super('Clue Loop: ' + code); this.code = code; }
}
const fail = code => { throw new ClueLoopUnavailable(code); };

function projection(board,history) {
  const fields = ['rows','columns','vertices','edges','cells','clues','fixed','marks',
    'editableEdgeIDs','clueConflicts','vertexConflicts','solved','canUndo'];
  if (!keys(board,fields) || board.rows!==3 || board.columns!==3 ||
      !sequence(board.vertices,16,(v,i)=>keys(v,['id','x','y']) && v.id===i &&
        v.x===i%4 && v.y===Math.floor(i/4)) ||
      !sequence(board.edges,24,(e,i)=>keys(e,['id','from','to']) && e.id===i &&
        integer(e.from,0,15) && integer(e.to,0,15)) ||
      !sequence(board.cells,9,(c,i)=>keys(c,['id','edges']) && c.id===i &&
        sequence(c.edges,4,e=>integer(e,0,23)) && new Set(c.edges).size===4) ||
      !sequence(board.clues,9,c=>c===null||integer(c,0,4)) ||
      !sequence(board.fixed,24,mark) || !sequence(board.marks,24,mark) ||
      !ids(board.editableEdgeIDs,24) || !ids(board.clueConflicts,9) || !ids(board.vertexConflicts,16) ||
      typeof board.solved!=='boolean' || typeof board.canUndo!=='boolean' ||
      board.canUndo !== (history.length>0) ||
      (board.solved||history.length===maxHistory) && board.editableEdgeIDs.length!==0 ||
      !equal(board.editableEdgeIDs,board.solved||history.length===maxHistory?[]:
        board.fixed.flatMap((m,i)=>m===0?[i]:[])) ||
      board.clueConflicts.some(i=>board.clues[i]===null)) fail('invalidResponse');

  // Structural geometry validation, not puzzle legality or generation.
  // No consumer-invented coordinates are ever sent to the engine.
  const edgePairs = new Set();
  for (const e of board.edges) {
    const a=board.vertices[e.from], b=board.vertices[e.to];
    const dx=b.x-a.x, dy=b.y-a.y;
    const expectedFrom=e.id<12 ? Math.floor(e.id/3)*4+e.id%3 : e.id-12;
    if(e.from!==expectedFrom||e.to!==expectedFrom+(e.id<12?1:4))fail('invalidResponse');
    if (!((dx===1&&dy===0)||(dx===0&&dy===1)) ||
        edgePairs.has(e.from+','+e.to)) fail('invalidResponse');
    edgePairs.add(e.from+','+e.to);
  }
  for (const cell of board.cells) {
    const topLeft = Math.floor(cell.id/3)*4 + cell.id%3;
    const corners = [topLeft,topLeft+1,topLeft+5,topLeft+4];
    for (let i=0;i<4;i++) {
      const e=board.edges[cell.edges[i]];
      const a=corners[i], b=corners[(i+1)%4];
      if (e.from!==Math.min(a,b)||e.to!==Math.max(a,b)) fail('invalidResponse');
    }
  }
  // Wire history is the only durable client record. Check that the returned
  // marks describe that exact history, without independently deciding whether
  // any move is legal, conflicting or solved.
  const marks=[...board.fixed];
  for(const [id,value] of history) {
    if(board.fixed[id]!==0) fail('invalidResponse');
    marks[id]=value;
  }
  if(!equal(marks,board.marks)) fail('invalidResponse');
  return board;
}
const staticGeometry = b => [
  b.rows,b.columns,b.vertices.map(v=>[v.id,v.x,v.y]),
  b.edges.map(e=>[e.id,e.from,e.to]),b.cells.map(c=>[c.id,c.edges]),b.clues,b.fixed
];
const midpoint = (board,id) => {
  const e=board.edges[id],a=board.vertices[e.from],b=board.vertices[e.to];
  return [(a.x+b.x)/2,(a.y+b.y)/2];
};
function adjacent(board,id,direction) {
  if(!['up','down','left','right'].includes(direction)) return id;
  const [x,y]=midpoint(board,id), options=[];
  for(const e of board.edges){
    const [px,py]=midpoint(board,e.id),dx=px-x,dy=py-y;
    const forward=direction==='up'?-dy:direction==='down'?dy:direction==='left'?-dx:dx;
    const cross=Math.abs(direction==='up'||direction==='down'?dx:dy);
    if(forward>0) options.push([forward*forward+cross*cross,cross,e.id]);
  }
  options.sort((a,b)=>a[0]-b[0]||a[1]-b[1]||a[2]-b[2]);
  return options[0]?.[2]??id;
}

/** request(text) -> raw UTF-8 JSON string, supplied by the product's actual
 * dedicated worker. commit({occurrence,identity,previous,next}) must resolve
 * true only after a durable compare-and-swap commit; false means a confirmed
 * no-write conflict. Throw/reject or any nonboolean reply means unknown outcome.
 * Either failure fences this instance until authoritative reload/recreation.
 * Occurrence is consumer-owned, never sent to the engine. */
export function createClueLoopController({request,identity,occurrence,history=[],commit}) {
  if(typeof request!=='function'||typeof commit!=='function' ||
     !keys(identity,['recipeVersion','difficulty','seed']) || identity.recipeVersion!==1 ||
     !['beginner','easy'].includes(identity.difficulty)||!seed(identity.seed) ||
     typeof occurrence!=='string'||!occurrence.trim()||!validHistory(history))
    throw new TypeError('Exact Clue Loop identity, occurrence, history, transport and commit are required.');
  const immutableIdentity=Object.freeze({...identity});
  const key=Object.freeze({family,schemaVersion,...immutableIdentity});
  let accepted=clone(history),scene=null,focused=null,busy=false,reloadReason=null,observationVersion=0n;
  const ensureWritable=()=>{if(reloadReason)fail('reloadRequired');};
  const snap=()=>scene===null?null:clone({board:scene,focusedEdgeID:focused});
  function choose(id){
    if(!scene||!integer(id,0,23)) fail('moveUnavailable');
    focused=id;return snap();
  }
  async function exclusive(fn){
    if(busy) fail('busy');
    busy=true;try{return await fn();}finally{busy=false;}
  }
  async function wire(operation,fields,expected){
    const text=JSON.stringify({...key,operation,...fields});
    if(encoder.encode(text).length>requestLimit) fail('requestTooLarge');
    const raw=await request(text);
    if(typeof raw!=='string'||encoder.encode(raw).length>responseLimit)fail('invalidResponse');
    let reply;try{reply=JSON.parse(raw);}catch{fail('invalidResponse');}
    // The dedicated engine returns canonical compact JSON. Reject duplicate
    // keys or ambiguously encoded replies instead of accepting last-key wins.
    if(JSON.stringify(reply)!==raw)fail('invalidResponse');
    if(keys(reply,['error','schemaVersion'])&&reply.schemaVersion===schemaVersion&&typeof reply.error==='string')
      fail(reply.error==='moveUnavailable'?'moveUnavailable':'engineRejected');
    if(!keys(reply,[...Object.keys(key),'history','board']))fail('invalidResponse');
    if(Object.entries(key).some(([k,v])=>reply[k]!==v))fail('identityMismatch');
    if(!validHistory(reply.history)||!equal(reply.history,expected))fail('historyMismatch');
    const board=projection(reply.board,reply.history);
    if(scene&&!equal(staticGeometry(scene),staticGeometry(board)))fail('geometryMismatch');
    return board;
  }
  async function mutate(operation,input){
    ensureWritable();
    if(!scene)fail('moveUnavailable');
    let next;
    if(operation==='mark'){
      if(!mark(input)||!scene.editableEdgeIDs.includes(focused)||scene.marks[focused]===input)fail('moveUnavailable');
      next=[...accepted,[focused,input]];
    }else if(operation==='undo'){
      if(!scene.canUndo)fail('moveUnavailable');
      next=accepted.slice(0,-1);
    }else{
      if(!scene.canUndo)fail('moveUnavailable');
      next=[];
    }
    const fields={history:accepted};
    if(operation==='mark')fields.input=[focused,input];
    const board=await wire(operation,fields,next);
    // The actual engine already replayed and accepted the action. Verify
    // the exact candidate by open before asking the consumer to persist.
    const replay=await wire('open',{history:next},next);
    if(!equal(replay,board))fail('invalidResponse');
    let receipt;
    try {
      receipt=await commit({occurrence,identity:clone(immutableIdentity),previous:clone(accepted),next:clone(next)});
    }catch{
      // The callback might have durably committed before losing its ack.
      // Do not allow another mutation or a replay of this stale local record.
      reloadReason='commitUnknown';fail(reloadReason);
    }
    if(receipt!==true){reloadReason=receipt===false?'commitRejected':'commitUnknown';fail(reloadReason);}
    accepted=next;scene=replay;observationVersion++;
    return snap();
  }
  const focusAction=fn=>{if(busy)fail('busy');return fn();};
  return Object.freeze({
    get current(){return snap();},get history(){return clone(accepted);},
    get reloadReason(){return reloadReason;},
    // Ephemeral confirmation observation; never included in persisted history or wire.
    get observationVersion(){return observationVersion;},
    open:()=>exclusive(async()=>{
      ensureWritable();
      const next=await wire('open',{history:accepted},accepted);
      scene=next;observationVersion++; if(focused===null)focused=scene.editableEdgeIDs[0]??scene.edges[0].id;
      return snap();
    }),
    focus:id=>focusAction(()=>choose(id)),
    step:delta=>focusAction(()=>{if(!scene||!(delta===-1||delta===1))fail('moveUnavailable');
      return choose(Math.max(0,Math.min(scene.edges.length-1,focused+delta)));}),
    move:direction=>focusAction(()=>{if(!scene)fail('moveUnavailable');return choose(adjacent(scene,focused,direction));}),
    mark:value=>exclusive(()=>mutate('mark',value)),
    undo:()=>exclusive(()=>mutate('undo')),
    restart:()=>exclusive(()=>mutate('restart'))
  });
}
