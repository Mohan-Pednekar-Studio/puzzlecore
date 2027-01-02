// Shared browser renderer. No generator, cut reconstruction, rotation matrix,
// crop calculation, answer key, difficulty admission or platform persistence.
const SVG = 'http://www.w3.org/2000/svg';
let nextView = 0;
const box = (doc, tag, text) => {
  const node = doc.createElement(tag);
  if (text !== undefined) node.textContent = text;
  return node;
};
const svg = (doc, tag, attrs) => {
  const node = doc.createElementNS(SVG, tag);
  for (const [k,v] of Object.entries(attrs)) node.setAttribute(k, String(v));
  return node;
};
const set = (node, attrs) => { for (const [k,v] of Object.entries(attrs)) node.setAttribute(k,String(v)); return node; };
const sides = ['top','right','bottom','left'];
const pieceLabel = piece => 'Piece ' + (piece.pieceID + 1) + ', ' +
  piece.screenEdges.map((edge,i) => sides[i] + ' ' + (edge===0?'flat':edge>0?'tab':'blank')).join(', ');

function draw(doc, container, drawing, scene, imageURL, clipID) {
  const points = drawing.clipOutline.map(({x,y})=>x+','+y).join(' ');
  const defs = svg(doc,'defs',{}), clip = svg(doc,'clipPath',{id:clipID,clipPathUnits:'userSpaceOnUse'});
  clip.append(svg(doc,'polygon',{points})); defs.append(clip);
  const group = svg(doc,'g',{'clip-path':'url(#'+clipID+')'});
  const {a,b,c,d,tx,ty} = drawing.sourceToScene;
  group.append(svg(doc,'image',{href:imageURL,x:0,y:0,width:scene.pictureWidth,height:scene.pictureHeight,
    preserveAspectRatio:'none',transform:'matrix('+[a,b,c,d,tx,ty].join(' ')+')'}));
  // The line traces the authoritatively projected polygon; no local cut maths.
  container.append(defs,group,svg(doc,'polygon',{points,fill:'none',stroke:'currentColor',
    'stroke-width':1,'vector-effect':'non-scaling-stroke'}));
}

const messages = {
  selectPiece:'Choose a piece first.',
  moveUnavailable:'That piece does not fit there in its current orientation.',
  busy:'Please wait for the current move.',
};
export function mountPictureJigsaw({root, controller, imageURL, imageDescription}) {
  if (!root?.ownerDocument || !controller || typeof imageURL!=='string' || !imageURL ||
      typeof imageDescription!=='string'||!imageDescription.trim()) throw new TypeError('Root, controller, image and image description are required.');
  const doc = root.ownerDocument, prefix='pc-jigsaw-'+(++nextView);
  const host = box(doc,'section'); host.className='pc-jigsaw';
  set(host,{'aria-label':'Picture jigsaw'});
  const instructions=box(doc,'p','Choose a piece, rotate if available, then choose a square on the board.');
  instructions.className='pc-jigsaw-instructions';
  const reference=box(doc,'details'), summary=box(doc,'summary','Reference picture');
  const image=box(doc,'img'); set(image,{src:imageURL,alt:imageDescription});
  image.className='pc-jigsaw-reference';
  reference.append(summary,image);
  const live=set(box(doc,'p'),{role:'status','aria-live':'polite','aria-atomic':'true',tabindex:'-1'});
  live.className='pc-jigsaw-status';
  const main=box(doc,'div'); main.className='pc-jigsaw-main';
  host.append(instructions,reference,live,main); root.append(host);
  let scene=null, pending=false, removed=false;
  const button=(label, key, action, disabled=false)=>{
    const el=set(box(doc,'button'),{type:'button','aria-label':label,'data-pc-focus':key});
    el.disabled=disabled||pending;
    el.addEventListener('click',()=>void perform(action,key));
    return el;
  };
  function focus(key) {
    const controls=[...main.querySelectorAll('[data-pc-focus]')];
    const target=controls.find(el=>el.dataset.pcFocus===key&&!el.disabled)
      ??controls.find(el=>!el.disabled);
    (target??live).focus({preventScroll:true});
  }
  function render() {
    if (removed) return;
    const active=doc.activeElement, restore=main.contains(active)?active.dataset.pcFocus:null;
    main.replaceChildren();
    if (!scene) return;
    const controls=box(doc,'div'); controls.className='pc-jigsaw-controls';
    const rotate=button('Rotate clockwise','rotate',()=>controller.rotate(),!scene.canRotate);
    rotate.textContent='Rotate ↻'; const undo=button('Undo','undo',()=>controller.undo(),!scene.canUndo);
    undo.textContent='Undo'; const clear=button('Clear selection','clear',()=>controller.clearSelection(),!scene.selection);
    clear.textContent='Clear'; controls.append(rotate,undo,clear);
    const board=box(doc,'div'); board.className='pc-jigsaw-board';
    board.style.aspectRatio=scene.pictureWidth+' / '+scene.pictureHeight;
    const picture=svg(doc,'svg',{viewBox:'0 0 '+scene.pictureWidth+' '+scene.pictureHeight,
      'aria-hidden':'true',focusable:'false',class:'pc-jigsaw-drawing'});
    for (const piece of scene.placed) draw(doc,picture,piece,scene,imageURL,prefix+'-board-'+piece.pieceID);
    const grid=set(box(doc,'div'),{role:'group','aria-label':'Board squares'});
    grid.className='pc-jigsaw-grid';
    grid.style.gridTemplateColumns='repeat('+scene.columns+', minmax(0, 1fr))';
    grid.style.gridTemplateRows='repeat('+scene.rows+', minmax(0, 1fr))';
    scene.cells.forEach((pieceID,cell)=>{
      const occupied=pieceID!==null&&pieceID!==undefined;
      const row=Math.floor(cell/scene.columns)+1,col=cell%scene.columns+1;
      const label='Row '+row+', column '+col+(occupied?', occupied by piece '+(pieceID+1):', empty');
      const control=button(label,'cell-'+cell,()=>controller.place(cell),scene.solved||occupied);
      control.className='pc-jigsaw-cell'; control.dataset.occupied=String(occupied);
      grid.append(control);
    });
    board.append(picture,grid);
    const tray=set(box(doc,'div'),{role:'group','aria-label':'Pieces'});
    tray.className='pc-jigsaw-tray';
    for (const piece of scene.tray) {
      const control=button(pieceLabel(piece),'piece-'+piece.pieceID,()=>controller.select(piece.pieceID),scene.solved);
      control.className='pc-jigsaw-piece';
      control.setAttribute('aria-pressed',String(scene.selection?.pieceID===piece.pieceID));
      const {minX,minY,maxX,maxY}=piece.bounds;
      const tile=svg(doc,'svg',{viewBox:[minX,minY,maxX-minX,maxY-minY].join(' '),'aria-hidden':'true',focusable:'false'});
      draw(doc,tile,piece,scene,imageURL,prefix+'-tray-'+piece.pieceID);
      const number=box(doc,'span',String(piece.pieceID+1)); number.setAttribute('aria-hidden','true');
      control.append(tile,number); tray.append(control);
    }
    main.append(controls,board,tray);
    if (restore&&!pending) focus(restore);
  }
  function status() {
    if (scene?.solved) return 'Picture completed.';
    if (!scene) return 'Preparing puzzle…';
    const count=scene.placed.length+' of '+scene.cells.length+' pieces placed.';
    return count+(scene.selection?' Piece '+(scene.selection.pieceID+1)+' selected.':' Choose a piece.');
  }
  async function perform(action, source) {
    if (pending||removed) return;
    pending=true; host.setAttribute('aria-busy','true');
    // Keep the actionable focus target stable during an async engine call.
    let target=source;
    try {
      scene=await action();
      if (source?.startsWith('piece-')) target=scene.canRotate?'rotate':scene.cells.findIndex(cell=>cell===null)>=0?'cell-'+scene.cells.findIndex(cell=>cell===null):source;
      if (source?.startsWith('cell-') && !scene.selection) target=scene.tray[0]?'piece-'+scene.tray[0].pieceID:'undo';
      live.textContent=status();
    } catch (error) {
      live.textContent=messages[error?.code]??'Puzzle unavailable. No new move was saved.';
    } finally {
      pending=false; host.setAttribute('aria-busy','false'); render();
      if (source&&!removed) focus(target);
    }
  }
  const ready=perform(()=>controller.open(),null);
  return Object.freeze({ready,destroy(){removed=true;host.remove();}});
}
