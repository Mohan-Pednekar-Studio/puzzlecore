import ctypes as c,json,sys
lib=c.CDLL(sys.argv[1])
fn=lib.practice_wire_v2_handle
fn.argtypes=[c.c_void_p,c.c_uint32,c.c_void_p,c.c_uint32,c.POINTER(c.c_uint32)]
fn.restype=c.c_uint32
def call(band,seed,entries=None,schema=2):
    q={'schemaVersion':schema,'recipeVersion':2,'family':'mineLogic','difficulty':band,
       'seed':seed,'operation':'generate' if entries is None else 'evaluate'}
    if entries is not None:q['entries']=entries
    data=json.dumps(q,separators=(',',':')).encode()
    out=c.create_string_buffer(65536);n=c.c_uint32()
    assert fn(data,len(data),out,65536,c.byref(n))==0
    result=json.loads(out.raw[:n.value]);assert 'solution' not in json.dumps(result)
    return result
for band in ['beginner','easy']:
    r=call(band,'12648430');p=r['markGrid'];seed=r['seed']
    assert p['symbols']==[0,1] and len(p['layout'])==p['size']**2
    assert all((g is None) if v==-1 else g==0 for v,g in zip(p['layout'],p['givens']))
    blank=p['givens'];assert call(band,seed,blank)['markGrid']==p
    edit=blank.copy();edit[edit.index(None)]=1
    assert 'error' not in call(band,seed,edit)
    edit[next(i for i,g in enumerate(blank) if g is not None)]=1
    assert call(band,seed,edit)['error']=='invalidInput'
    assert call(band,seed,schema=1)=={'error':'invalidRequest','schemaVersion':2}
    print(f'Mine Logic/{band} direct C public clue, edit, accepted replay, invalid given and wrong schema verified')
