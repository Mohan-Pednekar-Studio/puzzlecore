// Optional same-origin browser storage. No game mechanics, product namespace,
// account, cloud sync or provider. The caller supplies all scope/identity data.
const storeName='records', format=1, maxRevision=18446744073709551615n;
const utf8=new TextEncoder();
const keys=(value,expected)=>value&&typeof value==='object'&&!Array.isArray(value)&&
  Object.keys(value).length===expected.length&&expected.every(k=>Object.hasOwn(value,k));
const scopedString=(v,max)=>typeof v==='string'&&v.length>0&&v.length<=max&&v.trim()===v;
const validRevision=v=>typeof v==='string'&&/^[1-9][0-9]{0,19}$/.test(v)&&BigInt(v)<=maxRevision;
const validGeneration=v=>typeof v==='string'&&/^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/.test(v);

// Snapshot caller-owned envelopes once, before validation/key derivation.
// No dynamic getters or inherited values can select a different record.
function ownDataRecord(value,expected=null){
  if(!value||typeof value!=='object'||Array.isArray(value))
    throw new TypeError('Practice envelope must be a plain data object.');
  const prototype=Object.getPrototypeOf(value),names=Reflect.ownKeys(value);
  if((prototype!==Object.prototype&&prototype!==null)||names.some(k=>typeof k!=='string')||
     (expected&&(names.length!==expected.length||expected.some(k=>!names.includes(k)))))
    throw new TypeError('Practice envelope has invalid own fields or prototype.');
  const snapshot=Object.create(null);
  for(const name of names){
    const property=Object.getOwnPropertyDescriptor(value,name);
    if(!property||!property.enumerable||!Object.hasOwn(property,'value'))
      throw new TypeError('Practice envelope must contain only own data fields.');
    snapshot[name]=property.value;
  }
  return Object.freeze(snapshot);
}

// Canonical data only. No coercion of sparse arrays, nonfinite numbers,
// functions, enumerable accessors, or object prototypes into durable records.
function canonical(value,depth=0){
  if(depth>16)throw new TypeError('Practice data nesting is excessive.');
  if(value===null||typeof value==='boolean'||typeof value==='string')return JSON.stringify(value);
  if(typeof value==='number'&&Number.isSafeInteger(value)&&!Object.is(value,-0))return String(value);
  if(Array.isArray(value)){
    if(value.length>4096||Object.keys(value).length!==value.length)throw new TypeError('Invalid practice array.');
    const parts=[];
    for(let i=0;i<value.length;i++){
      const property=Object.getOwnPropertyDescriptor(value,String(i));
      if(!property||!Object.hasOwn(property,'value'))throw new TypeError('Invalid practice array entry.');
      parts.push(canonical(property.value,depth+1));
    }
    return '['+parts.join(',')+']';
  }
  if(value&&typeof value==='object'&&(Object.getPrototypeOf(value)===Object.prototype||Object.getPrototypeOf(value)===null)){
    const names=Object.keys(value).sort();
    if(names.length>32)throw new TypeError('Invalid practice object.');
    return '{'+names.map(name=>{
      const p=Object.getOwnPropertyDescriptor(value,name);
      if(!p||!Object.hasOwn(p,'value'))throw new TypeError('Invalid practice property.');
      return JSON.stringify(name)+':'+canonical(p.value,depth+1);
    }).join(',')+'}';
  }
  throw new TypeError('Practice data must be canonical JSON.');
}
function historyText(value){
  if(!Array.isArray(value))throw new TypeError('Input history must be an array.');
  const text=canonical(value);
  if(utf8.encode(text).length>65536)throw new TypeError('Input history is too large.');
  return text;
}
function identityText(value){
  const snapshot=ownDataRecord(value),values=Object.values(snapshot);
  if(values.length===0||values.length>12||values.some(v=>!(typeof v==='string'||Number.isSafeInteger(v))))
    throw new TypeError('Practice identity must be a nonempty flat value map.');
  const text=canonical(snapshot);
  if(utf8.encode(text).length>4096)throw new TypeError('Practice identity is too large.');
  return text;
}
function decodeRecord(value,scope){
  if(value===undefined)return null;
  if(!keys(value,['format','scope','identity','generation','revision','history'])||
     value.format!==format||value.scope!==scope||
     typeof value.identity!=='string'||typeof value.history!=='string'||
     !validGeneration(value.generation)||!validRevision(value.revision))
    throw new Error('Stored practice record is malformed.');
  if(utf8.encode(value.identity).length>4096||utf8.encode(value.history).length>65536||
     identityText(JSON.parse(value.identity))!==value.identity||
     historyText(JSON.parse(value.history))!==value.history)
    throw new Error('Stored practice record is malformed.');
  return value;
}
function openDatabase(factory,name){
  return new Promise((resolve,reject)=>{
    let abandoned=false;
    const request=factory.open(name,format);
    request.onupgradeneeded=()=>{
      const db=request.result;
      if(!db.objectStoreNames.contains(storeName))db.createObjectStore(storeName);
    };
    request.onblocked=()=>{abandoned=true;reject(new Error('Practice database upgrade blocked.'));};
    request.onerror=()=>reject(request.error??new Error('Practice database open failed.'));
    request.onsuccess=()=>{
      if(abandoned){request.result.close();return;}
      resolve(request.result);
    };
  });
}
function readObserved(db,key,scope){
  return new Promise((resolve,reject)=>{
    const tx=db.transaction(storeName,'readonly');
    let record,failure,finished=false;
    tx.oncomplete=()=>finished?resolve(record):reject(failure??new Error('Unacknowledged practice observation.'));
    tx.onabort=()=>reject(failure??tx.error??new Error('Practice observation aborted.'));
    const request=tx.objectStore(storeName).get(key);
    request.onsuccess=()=>{
      try{record=decodeRecord(request.result,scope);finished=true;}
      catch(error){failure=error;tx.abort();}
    };
  });
}
function writeCandidate(db,key,scope,identity,observed,next){
  return new Promise((resolve,reject)=>{
    // Same readwrite transaction for get, compare and put; no await between
    // IDB requests. Overlapping readwrite transactions are serialized by IDB.
    const tx=db.transaction(storeName,'readwrite',{durability:'strict'});
    let outcome,record,failure;
    tx.oncomplete=()=>outcome===true?resolve({written:true,record}):
      outcome===false?resolve({written:false}):reject(failure??new Error('Unacknowledged practice transaction.'));
    tx.onabort=()=>reject(failure??tx.error??new Error('Practice transaction aborted.'));
    // Do not silently fall back to an unsupported/default durability hint.
    if(tx.durability!=='strict'){
      failure=new Error('Strict IndexedDB durability is unavailable.');tx.abort();return;
    }
    const store=tx.objectStore(storeName),request=store.get(key);
    request.onsuccess=()=>{
      try{
        const actual=decodeRecord(request.result,scope);
        const matches=observed===null?actual===null:actual!==null&&
          actual.identity===identity&&actual.generation===observed.generation&&
          actual.revision===observed.revision&&actual.history===observed.history;
        if(!matches){outcome=false;return;} // No put; wait for tx.complete.
        const revision=observed===null?1n:BigInt(observed.revision)+1n;
        if(revision>maxRevision)throw new Error('Practice revision is exhausted.');
        record={format,scope,identity,generation:observed?.generation??globalThis.crypto.randomUUID(),
          revision:String(revision),history:next};
        const put=store.put(record,key);
        put.onsuccess=()=>{outcome=true;}; // Never resolve from request.success.
      }catch(error){failure=error;tx.abort();}
    };
  });
}

/** Open the authoritative record for one independent local-practice scope.
 * Identity is immutable per occurrence. No deletion/reset-to-absent path.
 * An absent record has empty history and a null revision, not a fake save.
 * A commit returns false only for an observed completed nonwrite conflict;
 * any other failure rejects. Both permanently fence this adapter instance.
 */
export async function openIndexedPracticeCAS({databaseName,scope,identity,indexedDB=globalThis.indexedDB}){
  const observedScope=ownDataRecord(scope,['product','slot','occurrence']);
  if(!indexedDB||typeof indexedDB.open!=='function'||!scopedString(databaseName,128)||
     !scopedString(observedScope.product,128)||!scopedString(observedScope.slot,128)||
     !scopedString(observedScope.occurrence,512))
    throw new TypeError('IndexedDB and exact consumer practice scope are required.');
  const scopeKey=Object.freeze([observedScope.product,observedScope.slot,observedScope.occurrence]);
  const scopeText=canonical(observedScope);
  const id=identityText(identity),db=await openDatabase(indexedDB,databaseName);
  let observed,closed=false,busy=false,fenced=false;
  db.onversionchange=()=>{closed=true;fenced=true;db.close();};
  try{
    observed=await readObserved(db,scopeKey,scopeText);
    if(closed)throw new Error('Practice database changed during observation.');
    if(observed&&observed.identity!==id)throw new Error('Practice occurrence identity mismatch.');
  }catch(error){db.close();throw error;}

  return Object.freeze({
    get history(){return JSON.parse(observed?.history??'[]');},
    get revision(){return observed?.revision??null;},
    get fenced(){return fenced||closed;},
    async commit(args){
      if(fenced||closed)throw new Error('Practice storage requires a fresh authoritative observation.');
      if(busy){
        // An overlapping call is outside this instance's sequential CAS
        // contract. Fence it permanently; the already in-flight transaction
        // still reports its own real outcome (never replace a true ack).
        fenced=true;
        throw new Error('Practice storage requires a fresh authoritative observation.');
      }
      busy=true;
      try{
        const {occurrence,identity:provided,previous,next}=ownDataRecord(args,['occurrence','identity','previous','next']);
        if(occurrence!==scopeKey[2]||identityText(provided)!==id||
           historyText(previous)!==(observed?.history??'[]'))
          throw new Error('Practice commit does not match the observed record.');
        const nextText=historyText(next);
        const result=await writeCandidate(db,scopeKey,scopeText,id,observed,nextText);
        if(!result.written){fenced=true;return false;}
        observed=result.record;return true;
      }catch(error){fenced=true;throw error;}
      finally{busy=false;}
    },
    close(){closed=true;fenced=true;db.close();}
  });
}
