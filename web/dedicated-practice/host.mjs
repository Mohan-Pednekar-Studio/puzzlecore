// Neutral composition only. The injected transport must implement the actual
// dedicated registry's descriptor, raw dispatch and accepted-record decoder.
import {createClueLoopController} from '../clue-loop/controller.mjs';
import {mountClueLoop} from '../clue-loop/view.mjs';
import {createBridgeNetworkController} from '../bridge-network/controller.mjs';
import {mountBridgeNetwork} from '../bridge-network/view.mjs';
import {openIndexedPracticeCAS} from '../storage/indexeddb-cas.mjs';

const routes=Object.freeze({
  clueLoopFence:Object.freeze({create:createClueLoopController,mount:mountClueLoop}),
  bridgeNetwork:Object.freeze({create:createBridgeNetworkController,mount:mountBridgeNetwork})
});
const encoder=new TextEncoder(), maxSeed=18446744073709551615n;
function exact(value,names){
  if(!value||typeof value!=='object'||Array.isArray(value)||
     ![Object.prototype,null].includes(Object.getPrototypeOf(value)))
    throw new TypeError('Expected an exact data envelope.');
  const own=Reflect.ownKeys(value),out=Object.create(null);
  if(own.length!==names.length||own.some(k=>!names.includes(k)))throw new TypeError('Unexpected envelope fields.');
  for(const k of names){
    const d=Object.getOwnPropertyDescriptor(value,k);
    if(!d?.enumerable||!Object.hasOwn(d,'value'))throw new TypeError('Expected an own data property.');
    out[k]=d.value;
  }
  return Object.freeze(out);
}
const json=(raw,limit)=>{
  if(typeof raw!=='string'||encoder.encode(raw).length>limit)throw new Error('Invalid dedicated engine response.');
  const data=JSON.parse(raw);
  if(JSON.stringify(data)!==raw)throw new Error('Noncanonical dedicated engine response.');
  return data;
};
const scopeString=(x,max)=>typeof x==='string'&&x.length>0&&x.length<=max&&x===x.trim();
const same=(a,b)=>JSON.stringify(a)===JSON.stringify(b);
const assert=(value,message)=>{if(!value)throw new Error(message);};
const idFields=['family','schemaVersion','recipeVersion','difficulty','seed'];
const descriptorFields=['family','schemaVersion','recipeVersion','supportedDifficulties','maximumHistoryActions','maximumRequestBytes','maximumResponseBytes'];
function prepare(scope,identity,transport){
  const selected=exact(identity,idFields);
  assert(Object.hasOwn(routes,selected.family)&&selected.schemaVersion===1&&selected.recipeVersion===1&&
    typeof selected.difficulty==='string'&&typeof selected.seed==='string'&&
    /^(0|[1-9][0-9]{0,19})$/.test(selected.seed)&&BigInt(selected.seed)<=maxSeed,'Invalid dedicated identity.');
  const key=exact(scope,['product','slot','occurrence']);
  assert(scopeString(key.product,128)&&scopeString(key.slot,128)&&scopeString(key.occurrence,512),'Invalid consumer scope.');
  const wire=exact(transport,['describe','request','validateRecord']);
  assert(Object.values(wire).every(fn=>typeof fn==='function'),'Actual dedicated transport required.');
  return {key,selected,wire,route:routes[selected.family]};
}
async function descriptor({selected,wire}){
  const value=exact(json(await wire.describe(),65536),['schemaVersion','families']);
  assert(value.schemaVersion===1&&Array.isArray(value.families)&&value.families.length===Object.keys(routes).length,'Invalid dedicated registry.');
  const entries=value.families.map(entry=>exact(entry,descriptorFields));
  assert(new Set(entries.map(e=>e.family)).size===entries.length&&entries.every(e=>
    Object.hasOwn(routes,e.family)&&e.schemaVersion===1&&e.recipeVersion===1&&
    Array.isArray(e.supportedDifficulties)&&e.supportedDifficulties.length>0&&
    e.supportedDifficulties.every(b=>typeof b==='string')&&new Set(e.supportedDifficulties).size===e.supportedDifficulties.length&&
    Number.isSafeInteger(e.maximumHistoryActions)&&e.maximumHistoryActions>0&&e.maximumHistoryActions<=4096&&
    Number.isSafeInteger(e.maximumRequestBytes)&&e.maximumRequestBytes>0&&e.maximumRequestBytes<=32768&&
    Number.isSafeInteger(e.maximumResponseBytes)&&e.maximumResponseBytes>0&&e.maximumResponseBytes<=65536),'Invalid dedicated descriptor.');
  const entry=entries.find(e=>e.family===selected.family);
  assert(entry?.supportedDifficulties.includes(selected.difficulty),'Unsupported dedicated difficulty.');
  return entry;
}
function recordText(identity,history){
  // These are exact Swift DedicatedPracticeRecord keys in sorted JSON order.
  return JSON.stringify({difficulty:identity.difficulty,family:identity.family,history,recipeVersion:identity.recipeVersion,
    schemaVersion:identity.schemaVersion,seed:identity.seed});
}
async function validateRecord({selected,wire},entry,history){
  assert(Array.isArray(history)&&history.length<=entry.maximumHistoryActions,'Invalid accepted history.');
  const raw=recordText(selected,history);
  assert(encoder.encode(raw).length<=entry.maximumRequestBytes,'Record exceeds dedicated bound.');
  const checked=await wire.validateRecord(selected.family,raw);
  assert(checked===raw,'Dedicated record replay did not acknowledge exact identity and history.');
}
// Platform-neutral conformance seam: bind an already observed atomic storage
// port. Production open below always uses the protected IndexedDB CAS.
async function bind(prepared,entry,storage){
  const {selected,key,wire,route}=prepared;
  let closed=false;
  const ensure=()=>assert(!closed&&!storage.fenced,'Dedicated storage must be observed afresh.');
  const portable=Object.freeze({recipeVersion:selected.recipeVersion,difficulty:selected.difficulty,seed:selected.seed});
  {
    ensure();
    const initial=storage.history;
    await validateRecord(prepared,entry,initial);
    ensure();
    const controller=route.create({identity:portable,occurrence:key.occurrence,history:initial,
      request:async text=>{
        ensure();
        const raw=await wire.request(selected.family,text);
        ensure();
        return raw;
      },
      commit:async args=>{
        ensure();
        const {occurrence,identity,previous,next}=exact(args,['occurrence','identity','previous','next']);
        const actual=exact(identity,['recipeVersion','difficulty','seed']);
        assert(occurrence===key.occurrence&&same(actual,portable)&&same(previous,storage.history),'Unexpected dedicated storage proposal.');
        await validateRecord(prepared,entry,next);
        ensure();
        // Full family and schema remain part of immutable storage identity,
        // even though existing family controllers use portable identity.
        return storage.commit({occurrence,identity:selected,previous,next});
      }});
    return Object.freeze({
      controller,
      get record(){ensure();assert(!controller.reloadReason,'Dedicated controller must be observed afresh.');
        return recordText(selected,controller.history);},
      close(){if(!closed){closed=true;storage.close();}}
    });
  }
}
export async function bindObservedDedicatedPractice({scope,identity,transport,storage}){
  try{
    const prepared=prepare(scope,identity,transport);
    return await bind(prepared,await descriptor(prepared),storage);
  }catch(error){storage.close();throw error;}
}

// A single mounted family with consumer-owned scope and actual origin-local
// atomic storage. Do not switch family/identity behind an open mount; close
// and observe the intended distinct record first.
export async function openDedicatedPracticeWeb({root,databaseName,scope,identity,transport,confirmRestart,signal}){
  assert(root?.ownerDocument,'A visible root container is required.');
  assert(confirmRestart===undefined||typeof confirmRestart==='function','Invalid restart confirmation.');
  const current=()=>assert(!signal?.aborted&&root.isConnected,'Dedicated mount is no longer current.');
  current();
  const prepared=prepare(scope,identity,transport);
  const entry=await descriptor(prepared);
  current();
  const storage=await openIndexedPracticeCAS({databaseName,scope:prepared.key,identity:prepared.selected});
  let session,mount,disposed=false;
  const destroy=()=>{
    if(disposed)return;
    disposed=true;
    signal?.removeEventListener('abort',destroy);
    mount?.destroy();
    if(session)session.close();else storage.close();
  };
  try{
    current();
    session=await bind(prepared,entry,storage);
    current();
    signal?.addEventListener('abort',destroy,{once:true});
    mount=prepared.route.mount({root,controller:session.controller,confirmRestart});
    await mount.ready;
    current();
    assert(!disposed,'Dedicated mount was destroyed.');
    // Some renderers contain their own visible error state; never claim an
    // accepted ready board merely because the renderer settled a promise.
    assert(session.controller.current!==null,'Dedicated board could not open.');
    return Object.freeze({get record(){return session.record;},destroy});
  }catch(error){destroy();throw error;}
}
