// The drawings of the machines and of the AMS units, part by part, in centimetres: feet on the floor at y = 0, y up, z towards the person.
// This is the source: `node build.mjs` makes parts.json from it, and the app reads parts.json.
// Shapes, paints and frames are the ones of MachineParts.swift. A paint "shell:0.5" is plastic, from black (0) to white (1).
// "shell:0.3:0.5" also gives its roughness.

const box = (name, size, position, radius, paint, frame) => ({ name, shape: 'box', size, position, radius, paint, frame });
const cylinder = (name, radius, height, position, paint, axis, frame) => ({ name, shape: 'cylinder', size: [radius, height], position, paint, axis, frame });
const nozzle = (size, position, frame) => ({ name: 'nozzle', shape: 'cone', size, position, paint: 'brass', frame });
/** A rectangle with round corners seen from the front, and the same seen from above. */
const panel = (name, size, position, radius, paint, more = {}) => ({ name, shape: 'panel', size, position, radius, paint, ...more });
const slab = (name, size, position, radius, paint, more = {}) => ({ name, shape: 'slab', size, position, radius, paint, ...more });
const profile = (name, width, position, points, chamfer, paint, more = {}) => ({ name, shape: 'profile', size: [width], position, points, chamfer, paint, ...more });
const sheen = (size, position, more = {}) => ({ name: 'sheen', shape: 'plane', size, position, paint: 'sheen', ...more });
/** n values spread evenly from a to b. */
const spread = (n, a, b) => Array.from({ length: n }, (_, i) => a + (b - a) * i / (n - 1));

/** What a screen shows: a line of text and four squares. */
const screenContent = (w, h, z) => [box('line', [w * .5, .24, .05], [-w * .12, h * .16, z], .02, 'screenText'),
  ...[0, 1, 2, 3].map(i => box('square', [w * .12, w * .12, .05], [-w * .29 + i * w * .195, -h * .2, z], .02, 'screenDetail'))];

/** A spool on its axle. `place`: the number of its slot, from 0. Without a spool in that slot, the app leaves these four parts out. */
const spool = (x, y, z, place, width = 5.8, radius = 9.8) => [
  { ...cylinder('filament', radius - 1.1, width, [x, y, z], 'spool', 'x'), place },
  ...[-1, 1].map(s => ({ ...cylinder('side', radius, .35, [x + s * width / 2, y, z], 'spoolSide', 'x'), place })),
  { ...cylinder('hub', 2.7, .2, [x + width / 2 + .2, y, z], 'dark', 'x'), place }];

/* ---------- Tints ---------- */

/** `shell`: front and posts. `side`: the panel on the right. `band`: the front of the H2. `rim`: the lit edge of a dark machine, which would
 *  otherwise get lost in the background of the panel. */
const TINTS = {
  A1mini: { shell: 'shell:0.84', head: 'shell:0.82', post: 'shell:0.8', grey: 'shell:0.5' }, A1: { shell: 'shell:0.84', head: 'shell:0.82', post: 'shell:0.81', grey: 'shell:0.56', foot: 'shell:0.68' },
  A2L: { shell: 'shell:0.75', post: 'shell:0.68' }, P1P: { shell: 'shell:0.23', side: 'shell:0.18', post: 'shell:0.07' },
  P1S: { shell: 'shell:0.27', side: 'shell:0.3', rim: 'shell:0.42' }, P2S: { shell: 'shell:0.54', side: 'shell:0.27', rim: 'shell:0.42' }, P3C: { shell: 'shell:0.25', side: 'shell:0.22', rim: 'shell:0.42' },
  X1: { shell: 'shell:0.75', side: 'shell:0.56' }, X1C: { shell: 'shell:0.71', side: 'shell:0.95' }, X1E: { shell: 'shell:0.35', side: 'shell:0.58' }, X2D: { shell: 'shell:0.33', side: 'shell:0.18', rim: 'shell:0.4' },
  H2S: { shell: 'shell:0.5', side: 'shell:0.44', band: 'shell:0.19' }, H2D: { shell: 'shell:0.7', side: 'shell:0.77', band: 'shell:0.17' }, H2DPro: { shell: 'shell:0.15', side: 'shell:0.15', band: 'shell:0.23', rim: 'shell:0.4' },
  H2C: { shell: 'shell:0.24', side: 'shell:0.26', band: 'shell:0.11', rim: 'shell:0.42' }, H3C: { shell: 'shell:0.75', side: 'shell:0.64' },
};

/* ---------- Open machines: the bed moves back and forth, the gantry goes up ---------- */

const plainHead = [
  box('shell', [5.4, 7.6, 4.4], [0, .9, 1.2], .8, 'white', 'head'), cylinder('fan', 1.55, .3, [0, 1.8, 3.42], 'dark', 'z', 'head'),
  { name: 'fan ring', shape: 'ring', size: [1.55, .16], position: [0, 1.8, 3.5], rotation: [90, 0, 0], paint: 'aluminium', frame: 'head' }, cylinder('fan hub', .55, .36, [0, 1.8, 3.5], 'brass', 'z', 'head'),
  box('heater block', [4.6, 1.7, 3.8], [0, -3.6, 1.2], .45, 'headBlock', 'head'), nozzle([.85, .16, 1.5], [0, -5.15, 1.2], 'head'),
  cylinder('sleeve', .75, 1.6, [0, 5.3, .6], 'grey', 'y', 'head'), cylinder('fitting', .45, 1.4, [0, 6.6, .6], 'dark', 'y', 'head'),
];
/** The head of the A1 and A1 mini: the filament comes in from the top, and the tube leaves from the housing behind, on the right. */
const tubeHead = tint => [box('shell', [5.4, 7.6, 4.4], [0, .9, 1.2], .8, tint.head, 'head'), ...plainHead.slice(1, 6),
  cylinder('filament inlet', .8, 3.4, [-.5, 6.2, .8], tint.head, 'y', 'head'), cylinder('collar', .62, .3, [-.5, 7.95, .8], 'dark', 'y', 'head'),
  box('housing', [2.6, 5.4, 3.2], [2.9, 2.4, -1.4], .5, 'shell:0.55', 'head'), box('tube outlet', [1.7, 1.6, 1.7], [2.5, 5.8, -1.5], .3, tint.head, 'head'), cylinder('fitting', .55, 1.1, [2.5, 7.1, -1.5], 'dark', 'y', 'head')];
const tiltedScreen = (position, w, h, tilt, frame) => ({ name: 'screen', shape: 'group', position, rotation: [tilt * 180 / Math.PI, 0, 0], parts: [
  box('frame', [w + .9, h + .9, .9], [0, 0, 0], .4, frame), box('glass', [w, h, .3], [0, 0, .42], .14, 'glass'), ...screenContent(w, h, .58)] });
/** The rail in the middle of a column: a darker strip and a thin line. */
const rail = (x, y, h, z) => [box('rail', [1.7, h, .16], [x - .5, y, z], .04, 'shell:0.66'), box('groove', [.16, h, .2], [x + .5, y, z], .02, 'shell:0.3')];

const A1mini = { parts: [
  box('base', [11, 4.2, 28], [-4.4, 2.1, 0], 1, TINTS.A1mini.shell), box('foot', [10.5, 3.4, 25], [7.2, 1.7, -1.6], .9, TINTS.A1mini.shell), box('gap', [3, 2.6, 24], [1.6, 1.6, -1], .3, TINTS.A1mini.grey),
  tiltedScreen([6.9, 2.7, 12.3], 8.6, 5.2, -.92, 'glass'), ...[0, 1, 2, 3, 4].map(i => box('slot', [.1, 1.5, .35], [12.46, 1.8, 1 + i * .9], .02, 'dark')),
  box('column', [4.8, 31, 4.6], [8, 18.4, -8.4], .35, TINTS.A1mini.post), ...rail(8, 18, 29, -6.06), box('cap', [5.1, 2.6, 5], [8, 34.8, -8.4], .7, TINTS.A1mini.grey),
  box('carriage', [6, 1.1, 17], [0, -.6, 0], .3, 'dark', 'bed'), box('bed', [18.4, .45, 18.4], [0, .3, 0], .2, 'aluminium', 'bed'), box('plate', [18.6, .3, 18.8], [0, .66, 0], .12, 'plate', 'bed'),
  box('arm', [27, 2, 1.7], [-3.5, 0, -4.9], .25, TINTS.A1mini.post, 'gantry'), box('groove', [26, .2, .15], [-3.5, .55, -4.02], .05, 'shell:0.42', 'gantry'),
  box('motor', [7.6, 5, 5.2], [9.8, .3, -4.4], .7, TINTS.A1mini.head, 'gantry'), box('motor side', [1.3, 4, 4.2], [13.9, .3, -4.6], .5, TINTS.A1mini.grey, 'gantry'),
  cylinder('fitting', .55, .9, [10.4, 3.1, -4.6], 'dark', 'y', 'gantry'), cylinder('tube', .32, 5, [10.4, 5.5, -4.6], 'shell:0.3:0.5', 'y', 'gantry'),
  box('arm end', [2.4, 2.8, 3], [-17.2, 0, -4.8], .5, TINTS.A1mini.grey, 'gantry'), box('bracket', [1.1, 2.6, 1.2], [-17.6, -2.2, -4.2], .3, TINTS.A1mini.grey, 'gantry'), box('wiper', [3.4, 1.2, 1.6], [-16.5, -3.7, -3.6], .35, 'grey', 'gantry'),
  ...tubeHead(TINTS.A1mini)],
  pose: { type: 'open', bed: [-4.4, 5.6, 0], bedTop: .81, head: [-6.5, -1.2], nozzle: -5.9, rest: 17, piece: [12.5, 4.4], feet: [[-4.4, 0, 11, 28], [7.2, -1.6, 10.5, 25]],
    cord: { head: [2.5, 7.6, -1.5], motor: [10.4, -4.6], top: 14.6, slope: .7, drop: [[10.9, -2, -5.4], [10.9, -13, -5.6], [14.5, 6, -11], [12.3, 1.5, -9.5]] }, rightLight: [60, 34, 30, 180] },
  view: { target: [.2, 19.2, 0], azimuth: 26, elevation: 11, height: 52.9 } };

const A1 = { parts: [
  box('base', [36, 4.2, 34], [-1, 2.1, 1], 1.6, TINTS.A1.shell), box('right foot', [8, 4.4, 24], [18.5, 2.2, -2], 1.2, TINTS.A1.foot), tiltedScreen([16.8, 6.2, 13], 9.2, 5.8, -.75, 'glass'),
  ...[-15.5, 17.5].flatMap(x => [box('column', [5, 37, 5], [x, 22.5, -8.6], .4, TINTS.A1.post), box('corner', [5.3, 3, 5.3], [x, 42, -8.6], .7, TINTS.A1.grey)]),
  box('crossbar', [30, 2.6, 4], [1, 42, -8.6], .4, TINTS.A1.post),
  box('carriage', [10, 1.2, 22], [0, -.6, 0], .3, 'dark', 'bed'), box('bed', [26, .5, 26], [0, .3, 0], .2, 'aluminium', 'bed'), box('plate', [26.3, .3, 26.5], [0, .7, 0], .12, 'plate', 'bed'),
  box('arm', [42, 2.2, 1.8], [0, 0, -4.9], .25, TINTS.A1.post, 'gantry'), box('groove', [40, .22, .15], [0, .6, -3.96], .05, 'shell:0.42', 'gantry'), box('motor', [8, 5.4, 5.6], [20.2, .3, -4.4], .7, TINTS.A1.head, 'gantry'),
  cylinder('fitting', .55, .9, [18.4, 3.3, -4.6], 'dark', 'y', 'gantry'), cylinder('tube', .32, 5, [18.4, 5.5, -4.6], 'shell:0.3:0.5', 'y', 'gantry'),
  box('arm end', [2.6, 3, 3.2], [-21.5, 0, -4.8], .5, TINTS.A1.grey, 'gantry'), box('bracket', [1.2, 2.6, 1.3], [-22, -2.2, -4.2], .3, TINTS.A1.grey, 'gantry'), box('wiper', [4, 1.3, 1.8], [-20.8, -3.6, -3.6], .35, 'grey', 'gantry'),
  ...tubeHead(TINTS.A1)],
  pose: { type: 'open', bed: [-1, 6, 0], bedTop: .85, head: [-4, -1.2], nozzle: -5.9, rest: 23, piece: [17, 5.6], feet: [[-1, 1, 36, 34], [18.5, -2, 8, 24]],
    cord: { head: [2.5, 7.6, -1.5], motor: [18.4, -4.6], top: 17.2, slope: .7, drop: [[21.6, -2.2, -5.4], [21.6, -18, -5.6], [30, 5, -14], [22.4, 1.4, -11]] }, rightLight: [60, 34, 30, 180] },
  view: { target: [.8, 23.8, 0], azimuth: 26, elevation: 11, height: 64 } };

/** The A1 in large, with two struts behind and the cable that comes out on the right. */
const A2L = { parts: [
  box('base', [43, 5.2, 41], [-2, 2.9, 2], 1.8, TINTS.A2L.shell), box('underside', [40, 1, 38], [-2, .5, 2], .3, 'dark'), tiltedScreen([19.6, 7.2, 17], 10, 6.2, -.75, 'dark'),
  ...[-19, 21].flatMap(x => [box('rear foot', [5.6, 5, 24], [x + .4, 2.5, -16.5], .9, 'dark'), box('column', [5.4, 43, 5.4], [x, 26.4, -8.6], .4, TINTS.A2L.post), box('groove', [1, 41, .2], [x + (x < 0 ? 1.4 : -1.4), 26, -5.86], .05, 'groove'),
    box('corner', [5.7, 3, 5.7], [x, 49, -8.6], .7, 'grey'), { ...box('strut', [2.4, 34, 3], [x + .6, 18.4, -18.2], .4, 'grey'), rotation: [24, 0, 0] }]),
  box('crossbar', [36, 2.6, 4], [1, 49, -8.6], .4, 'aluminium'),
  box('carriage', [12, 1.3, 26], [0, -.65, 0], .3, 'dark', 'bed'), box('bed', [33, .8, 32], [0, .3, 0], .3, 'aluminium', 'bed'), box('plate', [33.3, .3, 32.5], [0, .85, 0], .12, 'plate', 'bed'),
  box('arm', [50, 2.3, 1.8], [-.6, 0, -4.9], .25, 'aluminium', 'gantry'), box('groove', [48, .35, .15], [-.6, 0, -3.96], .05, 'groove', 'gantry'), box('motor', [9, 6, 6], [24, .3, -4.4], .8, 'shell:0.84', 'gantry'), cylinder('sleeve', .7, 3.9, [25, 5.1, -4.8], 'grey', 'y', 'gantry'),
  box('arm end', [2.6, 3, 3.2], [-26, 0, -4.8], .5, 'grey', 'gantry'), box('bracket', [1.2, 2.6, 1.3], [-26.5, -2.2, -4.2], .3, 'grey', 'gantry'), box('wiper', [4, 1.3, 1.8], [-25.3, -3.6, -3.6], .35, 'dark', 'gantry'),
  ...plainHead],
  pose: { type: 'open', bed: [-2, 7.2, 0], bedTop: 1, head: [-5, -1.2], nozzle: -5.9, rest: 29, piece: [21, 6.6], cable: [25, 0, -4.8], cableTop: 7, arc: 9.5, feet: [[-2, 2, 41, 39], [-18.6, -16.5, 5.6, 24], [21.4, -16.5, 5.6, 24]] },
  view: { target: [3.7, 28.8, 0], azimuth: 26, elevation: 11, height: 79.5 } };

/* ---------- Enclosures: the gantry stays at the top, the bed goes down ---------- */

const view = (target, height) => ({ target, azimuth: 24, elevation: 11, height });

/** Its origin is in the middle, 5.15 above the tip. `nozzles`: their offsets in x. */
function enclosureHead(nozzles = [0], width = 6, paint = 'shell:0.5', fan = 1.65) {
  return [box('shell', [width, 6, 5], [0, 0, 0], .9, paint, 'head'), cylinder('fan', fan, .3, [0, .4, 2.55], 'dark', 'z', 'head'),
    ...nozzles.flatMap(x => [box('heater block', [nozzles.length > 1 ? 2.9 : width - 1.2, 1.5, 4], [x, -3.1, 0], .35, 'headBlock', 'head'), nozzle([.95, .18, 1.5], [x, -4.4, 0], 'head')])];
}
/** A tool of the rack: the same head, narrow. */
const rackTool = (x, y, z, paint) => [box('tool', [2.9, 4.2, 3.6], [x, y, z], .5, paint), box('block', [2.5, 1.7, 3], [x, y - 2.8, z], .3, 'headBlock'), nozzle([.55, .14, .9], [x, y - 4, z])];

function enclosureScreen(kind, header, w, h, d) {
  if (kind === 'tablet') { const W = 14.2, H = 7.8; return { name: 'screen', shape: 'group', position: [-w / 2 + W / 2 + 1, h - 1.1, d / 2 + 1.3], rotation: [-12, 0, 0], parts: [
    panel('back', [W - .4, H - .4, 1], [.45, -.4, -.75], 1.1, 'shell:0.5', { chamfer: .25 }), panel('frame', [W, H, .8], [0, 0, 0], 1.1, 'dark', { chamfer: .25 }), panel('glass', [W - .5, H - .5, .3], [0, 0, .35], .9, 'glass'), ...screenContent(W - 2.4, H - 1.6, .58)] }; }
  if (kind === 'strip') return { name: 'screen', shape: 'group', position: [-w / 2 + 8.6, h - 2.3, d / 2 + .8], rotation: [-10, 0, 0], parts: [
    panel('frame', [14, 3.9, 1.2], [0, 0, 0], .8, 'shell:0.3', { chamfer: .25 }), panel('glass', [8.4, 3.1, .2], [-2.3, 0, .56], .5, 'glass'),
    box('line', [4.6, .3, .05], [-3.4, .55, .7], .02, 'screenText'), box('line', [3, .3, .05], [-4.2, -.45, .7], .02, 'screenDetail'),
    cylinder('wheel', 1.35, .25, [4.1, 0, .62], 'shell:0.5', 'z'), cylinder('wheel centre', .5, .3, [4.1, 0, .68], 'aluminium', 'z')] };
  return { name: 'screen', shape: 'group', position: [-w / 2 + 2.9 + 6.6, h - header / 2 - .1, d / 2 + .32], parts: [ // 'built-in': flush with the black band
    panel('frame', [12.6, 7.2, .2], [0, 0, 0], .9, 'headBlock'), panel('glass', [12.1, 6.7, .2], [0, 0, .05], .7, 'glass'), ...screenContent(10.6, 5.6, .17)] };
}

/** Every closed machine comes from here, with its own sizes.
 *  - w, h, d: width, height, depth. `header`, `footer`: the heights above and below the door.
 *  - `isBlack`: the black glass front of the H2, instead of a shell all around.
 *  - `window`: length, height, y and z of the window on the right side.
 *  - `tools`: the number of tools in the rack behind the door. `hasSpares`: spare nozzles seen through the window. */
function enclosure(o) {
  const { w, h, d, shell, side, header, footer, isBlack = false } = o, R = 3.6, wall = 1.1, post = o.post ?? 4.2, margin = o.margin ?? 2.5, foot = 1, F = d / 2; // F: the front
  const wallTop = isBlack ? h : h - header, wallBottom = foot + (isBlack ? 0 : footer), doorTop = h - header, doorW = w - 2 * margin, doorH = doorTop - (foot + footer), doorY = foot + footer + doorH / 2, L = [];
  // Body
  if (o.hasPlinth) L.push(slab('plinth', [w + .8, 1.1, d + .8], [0, .75, 0], R + .3, 'dark'));
  else for (const x of [-1, 1]) for (const z of [-1, 1]) L.push(cylinder('foot', 1.4, 1.1, [x * (w / 2 - 3.6), .55, z * (d / 2 - 3.6)], 'dark'));
  if (!isBlack) L.push(slab('base', [w, footer, d], [0, foot + footer / 2, 0], R, shell));
  L.push({ name: 'wall', shape: 'shell', size: [w, wallTop - wallBottom, d], position: [0, (wallTop + wallBottom) / 2, 0], radius: R, edge: wall, post, paint: shell });
  if (!isBlack) L.push(slab('roof', [w, header, d], [0, h - header / 2, 0], R, shell), slab('glass lid', [w - 4.6, .5, d - 7], [0, h + .1, -1.6], 2, 'topGlass'), cylinder('lid knob', 1.4, .8, [-1.5, h + .5, F - 4], 'aluminium'));
  else L.push(slab('black top', [w - 2.2, .6, d - 2.2], [0, h - .35, 0], R - 1, 'topGlass'), panel('black band', [doorW, header, .5], [0, h - header / 2 - .15, F + .05], .3, o.band), box('ceiling', [w - 3, 1, d - 3], [0, doorTop + .8, 0], .1, 'inside'),
    box('black footer', [doorW, footer, .5], [0, foot + footer / 2, F + .05], .1, 'plate'), box('lid handle', [10.5, 1.2, 2.6], [1, h + .5, F - 2.6], .4, 'headBlock'));
  // The panel of the right side, in one piece: it gives the machine its colour seen from the side.
  const sideSize = [d - 5.4, h - (isBlack ? 2.4 : 2)], sideY = foot + (h - foot) / 2 - .1, facingRight = { rotation: [0, 90, 0] };
  L.push(panel('side panel', [...sideSize, .5], [w / 2 + .02, sideY, -1.3], 1.2, side, { ...facingRight, chamfer: .2 }));
  if (o.rim) L.push(panel('rim', [...sideSize, .1], [w / 2 + .26, sideY, -1.3], 1.2, o.rim, { ...facingRight, chamfer: .03, edge: .28 }));
  // Inside
  L.push(box('back', [w - 2.4, doorH + 1, .4], [0, doorY, -d / 2 + wall + .3], .05, 'inside'), box('floor', [w - 2.4, .4, d - 2.4], [0, foot + footer + .1, 0], .05, 'inside'), box('left side', [.4, doorH + 1, d - 2.4], [-w / 2 + wall + .3, doorY, 0], .05, 'inside'));
  for (const x of [-1, 1]) L.push(cylinder('screw', .4, doorH, [x * (w / 2 - post - .4), doorY, 4], 'shell:0.34'));
  L.push(cylinder('screw', .4, doorH, [0, doorY, -d / 2 + 3.4], 'shell:0.34'));
  if (o.hasLightBar) L.push(box('light bar', [9, 1.3, 1.3], [-w / 2 + 11, doorTop - 6.2, F - 3.4], .4, 'shell:0.78'));
  // Door: black edge, smoked glass, handle
  const b = 1.1, zd = F + .15;
  L.push(box('door top', [doorW, b, .3], [0, doorTop - b / 2, zd], .08, 'glass'), box('door bottom', [doorW, b, .3], [0, foot + footer + b / 2, zd], .08, 'glass'));
  for (const x of [-1, 1]) L.push(box('door side', [b, doorH, .3], [x * (doorW / 2 - b / 2), doorY, zd], .08, 'glass'));
  L.push(box('door glass', [doorW - 2 * b + .3, doorH - 2 * b + .3, .2], [0, doorY, zd - .02], .05, 'doorGlass'), sheen([doorW - 2 * b, doorH - 2 * b], [0, doorY, zd + .16]));
  if (o.handle === 'pill') L.push(panel('handle', [5, 1.4, .9], [doorW / 2 - 1.4, doorY - .5, zd + .6], .69, 'shell:0.78', { chamfer: .3 }));
  else if (o.handle === 'bar') L.push(panel('handle', [1.6, 10, .9], [doorW / 2 - .8, doorY - .5, zd + .5], .6, 'headBlock', { chamfer: .3 }));
  // Right side: window, air inlets, notch at the bottom
  const X = w / 2 + .26;
  if (o.window) { const [length, height, y, z = 0] = o.window, seen = (thickness, dy, paint) => ({ name: 'rail seen inside', shape: 'box', size: [.12, thickness, length - 3], position: [X + .16, y + height / 2 - dy, z], radius: .02, paint });
    L.push(panel('window frame', [length + .7, height + .7, .2], [X, y, z], 2.5, o.windowFrame ?? 'shell:0.2', { ...facingRight, chamfer: .05 }), panel('window', [length, height, .3], [X + .04, y, z], 2.2, 'window', { ...facingRight, chamfer: .1 }));
    L.push(seen(.9, 4, 'shell:0.24'), seen(.6, 6.4, 'shell:0.18'), sheen([length - 1, height - 1], [X + .3, y, z], facingRight)); }
  if (o.hasInlets) for (const k of [0, 1]) L.push(box('air inlet', [.15, .45, d * .72], [X + .02, h - 6 - k * 1.8, 0], .05, 'headBlock'));
  if (o.hasNotch) L.push(box('notch', [.3, 1.7, d * .36], [X, foot + .75, -1], .1, 'dark'));
  L.push(enclosureScreen(o.screen, header, w, h, d));
  // Gantry, bed and head
  const headZ = 3, gantryY = doorTop - 3.4 - (F - headZ - 2.5) * .194 - (o.tools ? 7 : 0);
  L.push(box('rail', [w - 5, .9, .9], [0, 1.2, headZ - 3.1], .2, 'shell:0.4', 'gantry'), box('rail', [w - 5, .9, .9], [0, -1, headZ - 3.1], .2, 'shell:0.4', 'gantry'));
  const [bedW, bedD] = o.bed, isLarge = bedW > 30;
  L.push(box('bed', [bedW + 1, isLarge ? 1.7 : 1.4, bedD + 1], [0, isLarge ? -.15 : 0, 0], .3, isLarge ? 'shell:0.28' : 'shell:0.75', 'bed'), box('plate', [bedW, .3, bedD], [0, .85, 0], .12, 'plate', 'bed'));
  if (isLarge) L.push(box('bed edge', [bedW - 4, .9, .9], [0, -1.7, bedD / 2 + .2], .3, 'white', 'bed'));
  const nozzles = o.nozzles ?? [0];
  if (o.tools) { // The rack is just behind the door. At rest the carriage is empty; during a print it holds a tool, and the place of that tool is empty.
    const rackZ = F - 5.5, rackY = doorTop - 5, m = w / 2 - post - 2.6;
    L.push(box('rack', [w - 2 * post + 1, 1, 2.6], [0, rackY + 2.6, rackZ - .6], .3, 'headBlock'));
    spread(o.tools, -m, m).forEach((x, i) => rackTool(x, rackY, rackZ, o.head).forEach(part => L.push({ ...part, tool: i + 1 })));
    L.push(box('carriage', [5, 5.4, 4.2], [0, .6, 0], .8, 'headBlock', 'head'), ...enclosureHead([0], 4.6, o.head, 1.4).map(part => ({ ...part, condition: 'printing' })));
  } else L.push(...enclosureHead(nozzles, nozzles.length > 1 ? 7.4 : 6.2, o.head, o.fan));
  if (o.hasSpares) spread(6, -12, 12).forEach(z => L.push(box('spare nozzle', [.12, 9, 1.5], [X + .17, h - 27, z], .05, 'shell:0.3'), box('spare nozzle ring', [.12, 1.6, 2.2], [X + .19, h - 22, z], .05, 'shell:0.6')));
  return { parts: L, view: o.view,
    pose: { type: 'enclosed', gantry: gantryY, nozzle: -5.15, bedTop: 1, bed: [0, 0, headZ], gap: o.gap, head: [o.tools ? 1 : w / 2 - post - (isLarge ? 14 : 9.5), headZ], piece: isLarge ? [23, 7.5] : [19, 6], feet: [[0, 0, w - .6, d - .6]],
      innerLight: [-3, doorTop - 1.5, F - 6, 10], sideLight: [w / 2 + 40, h * .62, F + 14, 100] } };
}

const BED = [25.8, 25.8], LARGE_BED = [34, 32];
const x1 = { w: 38.9, h: 45.7, d: 38.9, header: 6.6, footer: 3, screen: 'tablet', handle: 'pill', hasLightBar: true, bed: BED, gap: 17, view: view([-1.7, 25.8, 0], 72) };
const p2 = { w: 39.2, h: 47.8, d: 40.6, header: 5.8, footer: 2.7, screen: 'tablet', handle: 'pill', hasNotch: true, head: 'shell:0.3', fan: 2.05, bed: BED, gap: 15, view: view([-1.7, 26.7, 0], 74.5) };
const h2 = { w: 49.2, h: 62.6, d: 51.4, isBlack: true, hasPlinth: true, header: 8.6, footer: 1, post: 4.4, margin: 3, screen: 'built-in', handle: 'bar', hasNotch: true, head: 'shell:0.28', bed: LARGE_BED, gap: 22, view: view([-1.2, 34.5, 0], 97.5) };
const h2Window = [39, 31, 41.5, -2], h2Nozzles = [-1.7, 1.7];
const h3c = enclosure({ ...TINTS.H3C, w: 49.3, h: 58.7, d: 57.1, header: 6.2, footer: 2.2, hasPlinth: true, post: 4.4, margin: 2.8, screen: 'tablet', handle: 'bar', hasNotch: true, window: [47, 15, 47, -1.3], head: 'shell:0.3', tools: 9, bed: LARGE_BED, gap: 20, view: view([-1.8, 51.4, 0], 136) });
const p3c = enclosure({ ...TINTS.P3C, w: 41.3, h: 54, d: 53.8, header: 6, footer: 2.6, post: 4.2, margin: 2.6, screen: 'tablet', handle: 'bar', hasNotch: true, hasInlets: true, head: 'shell:0.3', tools: 5, bed: BED, gap: 17, view: view([-1.8, 44.7, 0], 118) });

/** An open frame: the P1S without its walls. */
function p1p() {
  const w = 38.6, h = 45.8, d = 38.9, F = d / 2, X = w / 2, bottom = 4.4, height = h - 3 - bottom, y = bottom + height / 2, headZ = 3, { shell, side, post } = TINTS.P1P, L = [];
  for (const x of [-1, 1]) for (const z of [-1, 1]) L.push(cylinder('foot', 1.9, 1.2, [x * (X - 2.2), .6, z * (F - 2.2)], shell));
  L.push(slab('base', [w, 3.4, d], [0, 2.7, 0], 3.2, shell), slab('base floor', [w - 4, .4, d - 4], [0, 4.5, 0], 2, 'plate'));
  // The top is an empty frame, without a lid: the head is seen from above. Higher at the front than on the sides.
  L.push({ name: 'top frame', shape: 'rim', size: [w, 3.6, d], position: [0, h - 1.8, 0], radius: 3.2, edge: 1.6, paint: shell }, panel('header', [w - 5, 5.2, 1], [0, h - 2.6, F - .48], .3, shell));
  L.push(slab('front post', [3.8, height, 3.8], [X - 1.95, y, F - 1.95], 1.85, post), slab('front post', [2.8, height, 3.4], [-X + 1.5, y, F - 1.8], 1.3, post));
  for (const x of [-1, 1]) L.push(box('rear post', [2.4, height, 2.4], [x * (X - 1.3), y, -F + 1.4], .3, post), cylinder('screw', .45, height - 3, [x * (X - 4.8), y, 5], 'shell:0.55'));
  // On the right, a solid panel on the lower two thirds. On the left, nothing.
  L.push(box('side panel', [.6, 24.5, d - 5.4], [X - .7, bottom + 12.2, -1.1], .1, side), box('crossbar', [1.4, 2, d - 5], [X - .8, bottom + 25, -1.1], .2, shell), box('back', [w - 11, 25, .6], [4, bottom + 12.4, -F + 2], .1, side), cylinder('screw', .45, height - 3, [0, y, -F + 3.8], 'shell:0.55'));
  L.push(enclosureScreen('strip', 0, w, h, d));
  L.push(box('rail', [w - 5, .9, .9], [0, 1.2, headZ - 3.1], .2, 'shell:0.5', 'gantry'), box('rail', [w - 5, .9, .9], [0, -1, headZ - 3.1], .2, 'shell:0.5', 'gantry'), box('carriage', [3.2, 6.4, 4.4], [4, -.2, -.6], .6, 'dark', 'head'), ...enclosureHead([0], 5.8, 'shell:0.9'));
  L.push(box('bed', [26.8, 1.6, 26.8], [0, -.1, 0], .3, 'aluminium', 'bed'), box('plate', [25.8, .3, 25.8], [0, .85, 0], .12, 'plate', 'bed'));
  return { parts: L, view: view([-1.1, 25.5, 0], 71.5),
    pose: { type: 'enclosed', gantry: h - 5.2 - 3.4 - (F - headZ - 2.5) * .194, nozzle: -5.15, bedTop: 1, bed: [0, 0, headZ], gap: 17, head: [3, headZ], piece: [19, 6], feet: [[0, 0, w - .6, d - .6]], sideLight: [X + 40, h * .62, F + 14, 100] } };
}

/* ---------- AMS units ---------- */

// From the middle of their underside. `feet`: what stands on the floor when the unit is next to the machine: x, z, width, depth.
// A fifth number is a height above the floor: no contact, only a softer and lighter shadow.

/** The AMS and the AMS 2 Pro, 37 x 28 x 22.5: the same shape at this size. */
const ams = { feet: [[0, 0, 36, 27]], parts: [
  slab('bottom', [35.6, .8, 26.6], [0, .9, 0], 2, 'dark'), ...spread(4, -12.3, 12.3).flatMap((x, i) => [cylinder('motor', 2.7, 7.4, [x, 5, 9.4], 'grey'), cylinder('inlet', .8, .5, [x, 8.9, 10.2], 'brass'), ...spool(x, 11.8, -1, i)]),
  slab('tray', [37.2, 10.4, 28], [0, 5.9, 0], 2.4, 'smoked'), { name: 'tray edge', shape: 'rim', size: [37.8, .9, 28.6], position: [0, 11.3, 0], radius: 2.6, edge: 1, paint: 'headBlock' },
  cylinder('lid', 11, 34.6, [0, 11.6, -1], 'clear', 'x'), { name: 'glint', shape: 'sleeve', size: [11.1, 34.4], position: [0, 11.6, -1], paint: 'glint', axis: 'x' },
  ...[-1, 1].map(s => ({ name: 'lid ring', shape: 'ring', size: [11, .22], position: [s * 17.3, 11.6, -1], rotation: [0, 0, 90], paint: 'groove' }))] };

/** 11.4 x 28 x 24.5: a single spool. */
const amsHT = { feet: [[0, 0, 11, 27]], parts: [
  ...spool(0, 13.4, -1, 0), slab('tray', [11.4, 12, 28], [0, 6.4, 0], 1.8, 'headBlock'), panel('screen', [8.6, 6.4, .2], [0, 7, 14.05], .6, 'glass'), box('line', [4, .3, .05], [0, 8, 14.2], .02, 'screenText'),
  cylinder('lid', 10.9, 10.4, [0, 13.4, -1], 'clear', 'x'), { name: 'glint', shape: 'sleeve', size: [11, 10.2], position: [0, 13.4, -1], paint: 'glint', axis: 'x' },
  ...[-1, 1].map(s => ({ name: 'lid ring', shape: 'ring', size: [10.9, .22], position: [s * 5.2, 13.4, -1], rotation: [0, 0, 90], paint: 'groove' }))] };

/** 39.7 x 20.8 x 34.2, on the right of an A1. */
const amsLite = { feet: [[0, -1, 3, 22], [0, -9, 17, 3.4], [0, -1.5, 19, 21, 4]], parts: [{ name: 'AMS lite', shape: 'group', position: [0, 0, 0], rotation: [0, -6, 0], parts: [
  box('skid', [3, 1.4, 22], [0, .7, -1], .5, 'grey'), box('skid', [17, 1.4, 3.4], [0, .7, -9], .5, 'grey'), { ...box('leg', [2.8, 20, 5], [0, 10, -6.5], .8, 'grey'), rotation: [8, 0, 0] }, box('mount', [2.2, 17, 15], [0, 18.5, -2], 1, 'shell:0.82'),
  ...[[-6.2, 11.4, 4.4], [6.2, 11.4, 4.4], [-6.2, 24, -7.4], [6.2, 24, -7.4]].flatMap(([x, y, z], i) => spool(x, y, z, i, 6.4, 10)), ...[[-1, 11.4, 4.4], [1, 11.4, 4.4], [-1, 24, -7.4], [1, 24, -7.4]].map(([s, y, z]) => cylinder('axle', 2.4, 9.5, [s * 5.85, y, z], 'grey', 'x')),
  ...[-5, 5].map(x => cylinder('motor', 2.6, 6.4, [x, 26.5, 6], 'headBlock')), ...[-5, 5].map(x => cylinder('inlet', .9, .5, [x, 22.6, 8.4], 'brass', 'z'))] }] };

/** The AMS 3H (48 x 56.2 x 43 on the H3C) and the AMS 3P (40.5 x 50.5 x 39.5 on the P3C): a glass neck where the tubes run, and a round lid
 *  that rises towards the back. `y`: the top of the machine. The slots alternate: 0, 2, 4... at the front, 1, 3, 5... at the back. */
function builtInAMS(y, w, d, H, slots) {
  const all = Array.from({ length: slots }, (_, i) => i), front = all.filter(i => i % 2 === 0), rear = all.filter(i => i % 2);
  const s = H / 43, F = d / 2, m = w / 2 - 5.4, xs = spread(front.length, -m, m), step = xs[1] - xs[0], outline = e => [[F - 1 - e, y + (14 + e) * s, 2.5], [F - 1 - e, y + 35 * s - e, 7 - e], [-F + 3 + e, y + 43 * s - e, 10 - e], [-F + 3 + e, y + (23 + e) * s, 5]];
  const spoolY = z => y + (35 + 8 * (F - 1 - z) / (d - 4)) * s - 10.6, z1 = F - 11.6, z2 = -F + 15, slope = Math.atan(9 * s / (d - 4)) * 180 / Math.PI;
  return [
    // The neck
    ...[-1, 1].map(k => profile('neck side', 1.3, [k * (w / 2 - 1.5), 0, 0], [[F - 2, y, .4], [F - 2, y + 17 * s, .4], [-F + 9, y + 24.5 * s, .4], [-F + 1, y, .4]], .4, 'shell:0.22')),
    box('neck back', [w - 5, 21 * s, .6], [0, y + 10.5 * s, -F + 9], .1, 'inside'), box('neck bottom', [w - 4.6, 1.2, .5], [0, y + .6, F - 2.3], .15, 'dark'), box('neck glass', [w - 4, 14 * s, .3], [0, y + 7 * s, F - 2.4], .05, 'doorGlass'),
    ...xs.map(x => ({ name: 'tube', shape: 'tube', size: [.17], paint: 'shell:0.6', points: [[x * .85 - 5, y + .4, F - 9], [x * .85 - 3, y + 8 * s, F - 9], [x * .8, y + 13.5 * s, F - 10], [x * .8 + 6, y + 15.5 * s, F - 12]] })),
    // The lid
    ...[-1, 1].map(k => profile('lid side', 1.3, [k * (w / 2 - .65), 0, 0], outline(0), .5, 'shell:0.24')), profile('rim', .1, [w / 2 + .02, 0, 0], outline(.25), .03, 'shell:0.5', { hole: outline(.6) }),
    { ...box('lid floor', [w - 2.6, .6, d - 9], [0, y + 18.6 * s, 0], .1, 'inside'), rotation: [slope, 0, 0] }, box('lid back', [w - 2.6, 17 * s, .6], [0, y + 32 * s, -F + 5], .1, 'inside'),
    panel('lid band', [w - 2, 7.6 * s, 1], [0, y + 17.9 * s, F - 1.6], .5, 'shell:0.22'), box('lid edge', [w - 2.4, .5, .7], [0, y + 21.9 * s, F - 1.2], .2, 'shell:0.55'),
    ...rear.flatMap((place, i) => spool(xs[i] + step / 2, spoolY(z2), z2, place, 5, 9.4)), ...front.flatMap((place, i) => spool(xs[i], spoolY(z1), z1, place, 5, 9.4)),
    profile('lid glass', w - 2.7, [0, 0, 0], outline(.3), .1, 'lidGlass'), { name: 'glint', shape: 'sleeve', size: [6.9, w - 2.8], position: [0, y + 35 * s - 6, F - 8], paint: 'strongGlint', axis: 'x' },
    { name: 'sheen', shape: 'plane', size: [w - 2.8, d - 24], position: [0, y + (35 + 8 * (d / 2 - 1) / (d - 4)) * s - .1, 0], rotation: [-90 + slope, 0, 180], paint: 'lidSheen' }];
}
// These two machines are never sold without their AMS.
h3c.parts.push(...builtInAMS(59, 48, 56.2, 43, 9));
p3c.parts.push(...builtInAMS(54.3, 40.5, 50.5, 39.5, 7));

/* ---------- What build.mjs writes ---------- */

export const MACHINES = {
  'A1 mini': A1mini, A1, A2L, P1P: p1p(),
  P1S: enclosure({ ...x1, ...TINTS.P1S, h: 45.8, screen: 'strip', view: view([-1.2, 25.5, 0], 71.5) }),
  X1: enclosure({ ...x1, ...TINTS.X1 }), 'X1 Carbon': enclosure({ ...x1, ...TINTS.X1C }), X1E: enclosure({ ...x1, ...TINTS.X1E }),
  P2S: enclosure({ ...p2, ...TINTS.P2S }), X2D: enclosure({ ...p2, ...TINTS.X2D, window: [31.5, 10.5, 39, -1.9], windowFrame: 'shell:0.16', nozzles: [-1.6, 1.6] }),
  H2S: enclosure({ ...h2, ...TINTS.H2S }), H2D: enclosure({ ...h2, ...TINTS.H2D, window: h2Window, nozzles: h2Nozzles }), 'H2D Pro': enclosure({ ...h2, ...TINTS.H2DPro, window: h2Window, nozzles: h2Nozzles }),
  H2C: enclosure({ ...h2, ...TINTS.H2C, window: h2Window, nozzles: h2Nozzles, hasSpares: true }), H3C: h3c, P3C: p3c,
};

const AMS = 'AMS and AMS 2 Pro', HT = 'AMS HT', LITE = 'AMS lite';
export const MODULES = { [AMS]: ams, [HT]: amsHT, [LITE]: amsLite };

/** Where a unit stands: next to an open machine, the view then grows wider, or on top of an enclosure. */
const beside = (x, y, z, target, height) => ({ x, y, z, view: { target, height, width: 347 } });
const onTop = (y, z, target, height) => ({ x: 0, y, z, view: { target, height } });
const either = place => ({ [AMS]: place, [HT]: place });
/** An H2 shows an AMS and an AMS HT together. `sharedX`: their places in x when both are there. */
const both = place => ({ [AMS]: { ...place, sharedX: 5.4 }, [HT]: { ...place, sharedX: -19 } });
const onX1 = either(onTop(46, -2, [-1.4, 35.1, 0], 92)), onH2 = both(onTop(62.8, -3, [-.5, 48, 0], 126.5));

export const PLACES = {
  'A1 mini': { [LITE]: beside(40, 0, 4, [20.6, 22.3, 0], 63) },
  A1: { [LITE]: beside(50, 0, 6, [20.9, 24.5, 0], 72), [AMS]: beside(47, -.4, -7, [24.6, 25.4, 0], 72), [HT]: beside(35, -.4, -3, [10.4, 25.7, 0], 72) },
  A2L: { [LITE]: beside(58, 0, 8, [21.4, 28.1, 0], 83.5), [AMS]: beside(55, -.4, -6, [25.3, 29.6, 0], 83.5), [HT]: beside(41, -.4, -2, [10, 30.2, 0], 83.5) },
  P1P: either(onTop(45.9, -2, [-.9, 34.7, 0], 91)), P1S: either(onTop(46.1, -2, [-.9, 34.7, 0], 91)), X1: onX1, 'X1 Carbon': onX1, X1E: onX1,
  P2S: either(onTop(48.1, -2, [-1.5, 35.3, 0], 93)), X2D: either(onTop(48.1, -2, [-1, 40, 0], 103)),
  H2S: both(onTop(62.8, -3, [-1, 42.6, 0], 115)), H2D: onH2, 'H2D Pro': onH2, H2C: onH2,
};
