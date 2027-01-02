// Shared local-practice controller. The actual Swift/WASM worker is injected;
// the browser validates the response envelope and literal projection only.
const family = 'bridgeNetwork', schemaVersion = 1, maxHistory = 4096, maxEdges = 20;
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
  BigInt(v) <= 18446744073709551615n && String(BigInt(v))===v;
const validHistory = v => Array.isArray(v) && v.length <= maxHistory && dense(v) &&
  v.every(pair => sequence(pair,2,(x,i) => i===0 ? integer(x,0,maxEdges-1) : mark(x)));

// Snapshot caller envelopes before validation: getters or inherited fields
// cannot change the recipe/slot used by the engine or durable callback.
function identitySnapshot(value){
  if(!value||typeof value!=='object'||Array.isArray(value))return null;
  const proto=Object.getPrototypeOf(value),fields=['recipeVersion','difficulty','seed'];
  if((proto!==Object.prototype&&proto!==null)||Reflect.ownKeys(value).length!==fields.length)return null;
  const result={};
  for(const name of fields){
    const d=Object.getOwnPropertyDescriptor(value,name);
    if(!d||!d.enumerable||!Object.hasOwn(d,'value'))return null;
    result[name]=d.value;
  }
  return Object.freeze(result);
}
function historySnapshot(value){
  function arrayData(v,limit){
    if(!Array.isArray(v)||Object.getPrototypeOf(v)!==Array.prototype||v.length>limit||
       Reflect.ownKeys(v).length!==v.length+1)return null;
    const out=[];
    for(let i=0;i<v.length;i++){
      const d=Object.getOwnPropertyDescriptor(v,String(i));
      if(!d||!d.enumerable||!Object.hasOwn(d,'value'))return null;
      out.push(d.value);
    }
    return out;
  }
  const rows=arrayData(value,maxHistory);
  if(!rows)return null;
  const result=rows.map(row=>arrayData(row,2));
  return validHistory(result)?result:null;
}

export class BridgeNetworkUnavailable extends Error {
  constructor(code) { super('Bridge Network: ' + code); this.code = code; }
}
const fail = code => { throw new BridgeNetworkUnavailable(code); };

function projection(board,history) {
  const fields=['size','islands','edges','counts','legalCounts','islandConflicts','solved','canUndo'];
  if(!keys(board,fields)||board.size!==5||!dense(board.islands)||board.islands.length<8||board.islands.length>10||
     !board.islands.every((v,i)=>keys(v,['id','row','column','clue'])&&v.id===i&&integer(v.row,0,4)&&
       integer(v.column,0,4)&&integer(v.clue,1,8))||
     !dense(board.edges)||board.edges.length<1||board.edges.length>maxEdges||
     !board.edges.every((e,i)=>keys(e,['id','from','to'])&&e.id===i&&integer(e.from,0,board.islands.length-1)&&
       integer(e.to,0,board.islands.length-1))||
     !sequence(board.counts,board.edges.length,mark)||
     !sequence(board.legalCounts,board.edges.length,(counts,i)=>dense(counts)&&
       counts.every((v,j)=>mark(v)&&v!==board.counts[i]&&(j===0||counts[j-1]<v)))||
     !dense(board.islandConflicts)||!ids(board.islandConflicts,board.islands.length)||
     board.islandConflicts.some((v,i)=>i>0&&board.islandConflicts[i-1]>=v)||
     typeof board.solved!=='boolean'||typeof board.canUndo!=='boolean'||
     board.canUndo!==(history.length>0)||
     (board.solved||history.length===maxHistory)&&board.legalCounts.some(c=>c.length!==0))fail('invalidResponse');
  // Structural immutable geometry only, not crossing legality or solver.
  // Island IDs are row-major, edges are nearest-right then nearest-below.
  const positions=board.islands.map(v=>v.row*board.size+v.column);
  if(positions.some((p,i)=>i>0&&positions[i-1]>=p))fail('invalidResponse');
  const expected=[];
  for(const horizontal of [true,false]){
    for(const v of board.islands){
      const next=board.islands.find(w=>horizontal?v.row===w.row&&v.column<w.column:
        v.column===w.column&&v.row<w.row);
      if(next)expected.push({id:expected.length,from:v.id,to:next.id});
    }
  }
  if(!equal(board.edges.map(e=>[e.id,e.from,e.to]),expected.map(e=>[e.id,e.from,e.to])))fail('invalidResponse');
  const counts=Array(board.edges.length).fill(0);
  for(const [id,value] of history){
    if(!integer(id,0,counts.length-1)||counts[id]===value)fail('invalidResponse');
    counts[id]=value;
  }
  if(!equal(counts,board.counts))fail('invalidResponse');
  return board;
}
const staticGeometry=b=>[b.size,b.islands.map(v=>[v.id,v.row,v.column,v.clue]),
  b.edges.map(e=>[e.id,e.from,e.to])];
export const midpoint=(board,id)=>{
  const e=board.edges[id],a=board.islands[e.from],b=board.islands[e.to];
  return [(a.column+b.column)/2,(a.row+b.row)/2];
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
export function createBridgeNetworkController({request,identity,occurrence,history=[],commit}) {
  const immutableIdentity=identitySnapshot(identity), initialHistory=historySnapshot(history);
  if(typeof request!=='function'||typeof commit!=='function' ||
     !immutableIdentity || immutableIdentity.recipeVersion!==1 ||
     !['beginner','easy'].includes(immutableIdentity.difficulty)||!seed(immutableIdentity.seed) ||
     typeof occurrence!=='string'||!occurrence.trim()||!initialHistory)
    throw new TypeError('Exact Bridge Network identity, occurrence, history, transport and commit are required.');
  const key=Object.freeze({family,schemaVersion,...immutableIdentity});
  let accepted=initialHistory,scene=null,focused=null,busy=false,reloadReason=null,observationVersion=0n;
  const ensureWritable=()=>{if(reloadReason)fail('reloadRequired');};
  const snap=()=>scene===null?null:clone({board:scene,focusedEdgeID:focused});
  function choose(id){
    if(!scene||!integer(id,0,scene.edges.length-1)) fail('moveUnavailable');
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
    if(operation==='setCount'){
      if(!mark(input)||!scene.legalCounts[focused].includes(input))fail('moveUnavailable');
      next=[...accepted,[focused,input]];
    }else if(operation==='undo'){
      if(!scene.canUndo)fail('moveUnavailable');
      next=accepted.slice(0,-1);
    }else{
      if(!scene.canUndo)fail('moveUnavailable');
      next=[];
    }
    const fields={history:accepted};
    if(operation==='setCount')fields.input=[focused,input];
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
    // Ephemeral observation token for a confirmation dialog, not a persisted revision.
    get observationVersion(){return observationVersion;},
    open:()=>exclusive(async()=>{
      ensureWritable();
      const next=await wire('open',{history:accepted},accepted);
      scene=next;observationVersion++; if(focused===null)focused=scene.edges[0].id;
      return snap();
    }),
    focus:id=>focusAction(()=>choose(id)),
    step:delta=>focusAction(()=>{if(!scene||!(delta===-1||delta===1))fail('moveUnavailable');
      return choose(Math.max(0,Math.min(scene.edges.length-1,focused+delta)));}),
    move:direction=>focusAction(()=>{if(!scene)fail('moveUnavailable');return choose(adjacent(scene,focused,direction));}),
    setCount:value=>exclusive(()=>mutate('setCount',value)),
    undo:()=>exclusive(()=>mutate('undo')),
    restart:()=>exclusive(()=>mutate('restart'))
  });
}
