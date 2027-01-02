import test from 'node:test';
import assert from 'node:assert/strict';
import {pathToFileURL} from 'node:url';
import {readFile} from 'node:fs/promises';
import {setTimeout as wait} from 'node:timers/promises';
import {createClueLoopController} from '../controller.mjs';
import {mountClueLoop} from '../view.mjs';
import {hostWire} from './host-wire.mjs';

test('DOM structure and event wiring use actual C projection; no browser layout assertion',async()=>{
  const library=await import(process.env.JSDOM_MODULE?pathToFileURL(process.env.JSDOM_MODULE).href:'jsdom');
  const {JSDOM}=library.default??library;
  const dom=new JSDOM('<main id="a"></main><main id="b"></main>');
  const doc=dom.window.document,root=doc.querySelector('#a'),other=doc.querySelector('#b');
  const identity={recipeVersion:1,difficulty:'beginner',seed:'931'};
  let saved=[],otherSaved=[];
  const c=createClueLoopController({identity,occurrence:'one',request:hostWire,
    commit:({previous,next})=>{assert.deepEqual(previous,saved);saved=next;return true;}});
  const second=createClueLoopController({identity,occurrence:'two',request:hostWire,
    commit:({next})=>{otherSaved=next;return true;}});
  let approveRestart=false,confirmations=0;
  const a=mountClueLoop({root,controller:c,confirmRestart:()=>{confirmations++;return approveRestart;}}),b=mountClueLoop({root:other,controller:second});
  await Promise.all([a.ready,b.ready]);
  const controls=()=>Array.from(root.querySelectorAll('button'));
  const find=label=>controls().find(e=>e.getAttribute('aria-label')===label);
  const click=async(label)=>{
    const control=find(label);assert.ok(control&&!control.disabled);
    // These ordinary non-board controls exist in both compact and direct modes.
    control.click();
    for(let i=0;i<100&&root.querySelector('.pc-loop')?.getAttribute('aria-busy')==='true';i++)await wait(5);
    assert.equal(root.querySelector('.pc-loop').getAttribute('aria-busy'),'false');
  };
  const initial=c.current,first=initial.focusedEdgeID;
  const lines=root.querySelectorAll('.pc-loop-drawing line');
  assert.equal(lines.length,24);
  initial.board.edges.forEach((edge,i)=>{
    const from=initial.board.vertices[edge.from],to=initial.board.vertices[edge.to];
    assert.deepEqual(['x1','y1','x2','y2'].map(k=>Number(lines[i].getAttribute(k))),[from.x,from.y,to.x,to.y]);
  });
  assert.equal(root.querySelectorAll('.pc-loop-edge').length,24);
  assert.equal(root.querySelectorAll('.pc-loop-edge[aria-pressed="true"]').length,1);
  assert.match(root.querySelector('svg[role="img"]').getAttribute('aria-label'),/Row [1-3], column [1-3]:/);
  assert.match(root.querySelector('.pc-loop-current').textContent,/Unmarked/);
  await click('Next edge');assert.equal(c.current.focusedEdgeID,first+1);assert.deepEqual(saved,[]);
  await click('Previous edge');assert.equal(c.current.focusedEdgeID,first);
  await click('Select');assert.deepEqual(saved,[[first,2]]);
  assert.match(root.querySelector('.pc-loop-current').textContent,/Selected/);
  await click('Exclude');assert.deepEqual(saved,[[first,2],[first,1]]);
  await click('Clear');assert.deepEqual(saved,[[first,2],[first,1],[first,0]]);
  await click('Undo');assert.deepEqual(saved,[[first,2],[first,1]]);
  await click('Restart');assert.deepEqual(saved,[[first,2],[first,1]]);
  assert.equal(c.reloadReason,null);assert.equal(root.querySelector('[role="status"]').textContent,'Restart cancelled.');
  approveRestart=true;await click('Restart');assert.deepEqual(saved,[]);assert.equal(confirmations,2);
  assert.ok(find('Undo').disabled&&find('Restart').disabled);assert.deepEqual(otherSaved,[]);
  assert.deepEqual(second.history,[]);
  const css=await readFile(new URL('../style.css',import.meta.url),'utf8');
  assert.match(css,/min-inline-size:\s*44px;\s*min-block-size:\s*44px/);
  assert.match(css,/width:\s*44px;\s*height:\s*44px/);
  assert.match(css,/@container \(min-width: 308px\)/);
  a.destroy();b.destroy();assert.equal(doc.querySelectorAll('.pc-loop').length,0);
});
