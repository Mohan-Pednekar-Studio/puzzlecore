// Transport-neutral, local-practice controller. The Swift engine owns every
// geometry, rule, replay and solve decision; this module only submits inputs.
const FAMILY = 'pictureJigsaw';
const MAX_REQUEST_BYTES = 4096;
const MAX_RESPONSE_BYTES = 65536;
const encoder = new TextEncoder();

export class PictureJigsawUnavailable extends Error {
  constructor(code) { super('Picture jigsaw: ' + code); this.code = code; }
}
const fail = code => { throw new PictureJigsawUnavailable(code); };
const clone = value => structuredClone(value);

export function createPictureJigsawController({request, identity, placements = [], commit}) {
  if (typeof request !== 'function' || typeof commit !== 'function') throw new TypeError('A wire transport and consumer commit callback are required.');
  const keys = {family:FAMILY, schemaVersion:1, recipeVersion:identity.recipeVersion,
    seed:identity.seed, difficulty:identity.difficulty};
  let history = clone(placements), scene = null, busy = false;

  async function wire(operation, fields) {
    const text = JSON.stringify({...keys, operation, ...fields});
    if (encoder.encode(text).length > MAX_REQUEST_BYTES) fail('requestTooLarge');
    const raw = await request(text);
    if (typeof raw !== 'string' || encoder.encode(raw).length > MAX_RESPONSE_BYTES) fail('invalidResponse');
    let reply;
    try { reply = JSON.parse(raw); } catch { fail('invalidResponse'); }
    if (!reply || typeof reply !== 'object' || Array.isArray(reply)) fail('invalidResponse');
    if (reply.error) fail(reply.error === 'moveUnavailable' ? 'moveUnavailable' : 'engineRejected');
    if (Object.entries(keys).some(([key,value]) => reply[key] !== value)) fail('identityMismatch');
    return reply;
  }

  async function projection(inputs, selection) {
    const {presentation} = await wire('presentation', {placements:inputs, selection});
    if (!presentation || !Array.isArray(presentation.tray) || !Array.isArray(presentation.placed) ||
        !Array.isArray(presentation.cells) || presentation.rows * presentation.columns !== presentation.cells.length ||
        !Number.isSafeInteger(presentation.pictureWidth) || presentation.pictureWidth<=0 ||
        !Number.isSafeInteger(presentation.pictureHeight) || presentation.pictureHeight<=0) fail('invalidResponse');
    return presentation;
  }

  async function exclusive(fn) {
    if (busy) fail('busy');
    busy = true;
    try { return await fn(); } finally { busy = false; }
  }

  async function action(operation, fields = {}) {
    const reply = await wire(operation, {placements:history, ...fields});
    if (!Array.isArray(reply.placements)) fail('invalidResponse');
    // First prove replay/projection of the exact candidate. Commit only after
    // the engine accepts it. The callback owns persistence/CAS and may reject.
    const next = await projection(reply.placements, null);
    await commit(clone(reply.placements), clone(history));
    history = clone(reply.placements);
    scene = next;
    return clone(scene);
  }

  return Object.freeze({
    get current() { return scene === null ? null : clone(scene); },
    get placements() { return clone(history); },
    open: () => exclusive(async () => {
      scene = await projection(history, null);
      return clone(scene);
    }),
    select: pieceID => exclusive(async () => {
      scene = await projection(history, {pieceID, quarterTurns:0});
      return clone(scene);
    }),
    clearSelection: () => exclusive(async () => {
      scene = await projection(history, null);
      return clone(scene);
    }),
    rotate: () => exclusive(async () => {
      if (!scene?.canRotate || !scene.selection) fail('moveUnavailable');
      const {pieceID,quarterTurns} = scene.selection;
      scene = await projection(history,{pieceID,quarterTurns:(quarterTurns+1)%4});
      return clone(scene);
    }),
    place: cell => exclusive(async () => {
      if (!scene?.selection) fail('selectPiece');
      return action('place',{placement:{...scene.selection,cell}});
    }),
    undo: () => exclusive(() => action('undo')),
  });
}
