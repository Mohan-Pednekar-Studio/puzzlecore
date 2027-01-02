import ctypes as c,json,sys
lib=c.CDLL(sys.argv[1])
fn=lib.practice_wire_v2_handle;fn.argtypes=[c.c_void_p,c.c_uint32,c.c_void_p,c.c_uint32,c.POINTER(c.c_uint32)];fn.restype=c.c_uint32
def call(family,band,seed,entries=None,inputs=None):
    req={'schemaVersion':2,'family':family,'recipeVersion':2,'difficulty':band,'seed':seed,'operation':'generate' if entries is None else 'evaluate'}
    if entries is not None:req['entries']=entries
    if inputs is not None:req['inputs']=inputs
    data=json.dumps(req,separators=(',',':')).encode();out=c.create_string_buffer(65536);n=c.c_uint32()
    assert fn(data,len(data),out,65536,c.byref(n))==0
    result=json.loads(out.raw[:n.value]); assert 'solution' not in json.dumps(result)
    return result
for family,bands in [('mapColouring',['beginner','easy']),('shapeFit',['easy','medium'])]:
    for band in bands:
        r=call(family,band,'12648430'); assert 'error' not in r,r; seed=r['seed']; p=r['spatial']; entries=p['givens']
        if family=='mapColouring':
            i=entries.index(None); rr=call(family,band,seed,entries,[i,1])['spatial']['editedEntries']
            assert rr!=entries and all(rr[j]==(1 if p['layout'][j]==p['layout'][i] else entries[j]) for j in range(len(entries)))
            assert call(family,band,seed,rr,[i,0])['spatial']['editedEntries']==entries
        else:
            opts=p['pieceOrientations'][0]; assert opts
            first=None
            for k in range(len(opts)):
                anchors=call(family,band,seed,entries,[1,k,-1])['spatial']['legalAnchors']
                if anchors: first=(k,anchors[0]); break
            assert first is not None; k,i=first
            rr=call(family,band,seed,entries,[1,k,i])['spatial']['editedEntries']
            assert rr.count(1)==len(opts[k])
            assert call(family,band,seed,rr,[1,-1,-1])['spatial']['editedEntries']==entries
        print(f'{family}/{band} shared C edit/undo verified')
