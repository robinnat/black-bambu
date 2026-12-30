// Makes parts.json, the file the app reads, from machines.js.
// Usage: node docs/design/printers/build.mjs
import { writeFileSync } from 'node:fs';
import { MACHINES, MODULES, PLACES } from './machines.js';

const rounded = v => typeof v === 'number' ? Math.round(v * 1000) / 1000 : Array.isArray(v) ? v.map(rounded) : v && typeof v === 'object' ? Object.fromEntries(Object.entries(v).map(([k, w]) => [k, rounded(w)])) : v;
const file = { unit: 'centimetre, y up, z towards the person, floor at y = 0', machines: MACHINES, modules: MODULES, places: PLACES };
writeFileSync(new URL('parts.json', import.meta.url), JSON.stringify(rounded(file)).replace(/\{"name"/g, '\n{"name"') + '\n'); // one part per line
console.log('parts.json:', Object.entries(MACHINES).map(([name, machine]) => `${name} ${machine.parts.length}`).join(', '));
