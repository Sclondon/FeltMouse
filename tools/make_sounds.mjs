// Makes the game's two small sounds: node tools/make_sounds.mjs
//   sounds/cookie.wav  two soft bell notes, when he finds a cookie
//   sounds/mew.wav     a short questioning mew, when the cat notices him
import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';

const ROOT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..');
const RATE = 22050;

function save(name, seconds, at) {
  const n = Math.floor(seconds * RATE);
  const wave = Array.from({ length: n }, (_, i) => at(i / RATE));
  const peak = Math.max(...wave.map(Math.abs));
  const out = Buffer.alloc(44 + n * 2);
  out.write('RIFF', 0); out.writeUInt32LE(36 + n * 2, 4); out.write('WAVEfmt ', 8);
  out.writeUInt32LE(16, 16); out.writeUInt16LE(1, 20); out.writeUInt16LE(1, 22);
  out.writeUInt32LE(RATE, 24); out.writeUInt32LE(RATE * 2, 28); out.writeUInt16LE(2, 32); out.writeUInt16LE(16, 34);
  out.write('data', 36); out.writeUInt32LE(n * 2, 40);
  wave.forEach((v, i) => out.writeInt16LE(Math.round(v / peak * 0.7 * 32767), 44 + i * 2));
  fs.mkdirSync(path.join(ROOT, 'sounds'), { recursive: true });
  fs.writeFileSync(path.join(ROOT, 'sounds', name), out);
}

const bell = (t, hz) => t < 0 ? 0 : Math.min(t / 0.004, 1) * (Math.exp(-t * 7) * Math.sin(2 * Math.PI * hz * t)
  + 0.3 * Math.exp(-t * 13) * Math.sin(2 * Math.PI * hz * 2.76 * t));
save('cookie.wav', 0.75, (t) => (bell(t, 1174.7) + bell(t - 0.09, 1568)) * Math.min((0.75 - t) / 0.1, 1));

let phase = 0;
save('mew.wav', 0.62, (t) => {
  const u = t / 0.62;
  const hz = 520 + 330 * Math.sin(Math.PI * Math.min(u * 1.15, 1)) ** 1.5 + 12 * Math.sin(t * 38);
  phase += 2 * Math.PI * hz / RATE;
  const open = Math.sin(Math.PI * u);  // the mouth opens and shuts: more of the upper notes in the middle
  const voice = Math.sin(phase) + (0.25 + 0.5 * open) * Math.sin(phase * 2) + 0.4 * open * Math.sin(phase * 3) + 0.15 * open * Math.sin(phase * 4);
  return voice * Math.min(u / 0.12, 1) * Math.min((1 - u) / 0.35, 1);
});
