"""Grip slider page: the Streamer's right hand (man / woman) in 3D with a slider per finger joint, the thumb and
the selfie stick's place, for the owner to shape the fist by hand.

    & $g --headless --path . --script res://tools/export_hand.gd    (GLB + neutral pose -> export/grip_page)
    python tools/make_grip_page.py                                   (-> export/grip_sliders.html, one file)

The page needs internet once (three.js from jsdelivr). Copy gives one `GRIP ...` line per body to paste back.
"""
import base64
import json
import pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / "export" / "grip_page"
OUT = ROOT / "export" / "grip_sliders.html"

def b64(name):
    return base64.b64encode((SRC / name).read_bytes()).decode()

data = {
    "bones": json.loads((SRC / "bones.json").read_text()),
    "glb": {"1": b64("person_1.glb"), "6": b64("person_6.glb"), "stick": b64("stick.glb")},
    "defaults": json.loads((SRC / "defaults.json").read_text()) if (SRC / "defaults.json").exists() else {},
}

HTML = r"""<!DOCTYPE html>
<html><head><meta charset="utf-8"><title>Skyfare: selfie stick grip</title>
<style>
body{margin:0;font:13px system-ui,sans-serif;background:#2a2d33;color:#ddd;display:flex;height:100vh;overflow:hidden}
#view{flex:1;position:relative}
#view canvas{display:block}
#side{width:380px;overflow-y:auto;padding:10px 12px;background:#1e2025;box-sizing:border-box}
h2{font-size:14px;margin:14px 0 4px;color:#ffd257}
h1{font-size:15px;margin:2px 0 6px}
.row{display:grid;grid-template-columns:96px 1fr 52px;gap:6px;align-items:center;margin:2px 0}
.row input[type=range]{width:100%}
.row input[type=number]{width:50px;background:#111;color:#eee;border:1px solid #444}
button{background:#3a3f48;color:#eee;border:1px solid #555;padding:4px 8px;margin:2px;cursor:pointer;border-radius:3px}
button.on{background:#ffd257;color:#111}
.note{color:#999;font-size:12px;line-height:1.4}
#views{position:absolute;left:8px;top:8px}
textarea{width:100%;height:80px;background:#111;color:#cfc;font:11px monospace}
</style>
<script type="importmap">{"imports":{"three":"https://cdn.jsdelivr.net/npm/three@0.160.0/build/three.module.js","three/addons/":"https://cdn.jsdelivr.net/npm/three@0.160.0/examples/jsm/"}}</script>
</head><body>
<div id="view"><div id="views">
<button data-v="palm">Palm side</button><button data-v="back">Back of hand</button><button data-v="thumb">Thumb side</button>
<button data-v="pinky">Little finger side</button><button data-v="top">Fingertips end</button><button data-v="arm">Whole arm</button>
</div></div>
<div id="side">
<h1>Selfie stick grip (right hand)</h1>
<div class="note">Drag in the picture to turn the camera, wheel to zoom, right-drag to pan. Each body keeps its own
values (saved in this browser). The left hand will be made as a mirror of the right one.
When it looks right: <b>Copy</b> and paste the lines in chat.</div>
<div style="margin-top:6px">
<button id="b1">Man</button><button id="b6">Woman</button>
<button id="same">Copy this body's values to the other</button>
</div>
<div><label><input type="checkbox" id="ghost"> See-through handle</label>
<button id="auto">Put the stick in the fist</button><button id="reset">Reset this body</button></div>
<div id="sliders"></div>
<h2>Result</h2>
<button id="copy">Copy</button>
<textarea id="out" readonly></textarea>
</div>
<script>window.GRIP = __DATA__;</script>
<script type="module">
import * as THREE from 'three';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {OrbitControls} from 'three/addons/controls/OrbitControls.js';

const D = window.GRIP;
const FINGERS = ['Index', 'Middle', 'Ring', 'Pinky'];
const deg = Math.PI / 180;
// Slider list: [key, label, min, max, default]. Fingers: bends at joints 2 (knuckle), 3, 4 and sideways at the knuckle.
const fistDef = {Index: [72, 83, 54, -6], Middle: [72, 83, 54, -1], Ring: [72, 83, 54, 3], Pinky: [76, 87, 57, 7]};
const SL = [];
for (const f of FINGERS) {
  SL.push(['h', f]);
  SL.push([f + '2', 'knuckle bend', -30, 120, fistDef[f][0]]);
  SL.push([f + '3', 'middle bend', -20, 130, fistDef[f][1]]);
  SL.push([f + '4', 'tip bend', -20, 110, fistDef[f][2]]);
  SL.push([f + 's', 'sideways', -30, 30, fistDef[f][3]]);
}
const td = [0, 0, 0, 20, 30];
SL.push(['h', 'Thumb']);
SL.push(['T1x', 'root up / down', -120, 120, td[0]]);
SL.push(['T1z', 'root across palm', -120, 120, td[1]]);
SL.push(['T1y', 'root twist', -90, 90, td[2]]);
SL.push(['T2', 'middle bend', -40, 110, td[3]]);
SL.push(['T3', 'tip bend', -40, 110, td[4]]);
SL.push(['h', 'Stick (in the wrist\'s own frame)']);
SL.push(['px', 'move X (mm)', -150, 150, 0]);
SL.push(['py', 'move Y (mm)', -150, 150, 60]);
SL.push(['pz', 'move Z (mm)', -150, 150, 0]);
SL.push(['rx', 'tilt X (deg)', -180, 180, 0]);
SL.push(['ry', 'tilt Y (deg)', -180, 180, 0]);
SL.push(['rz', 'tilt Z (deg)', -180, 180, 0]);
SL.push(['hr', 'handle radius (mm)', 6, 20, Math.round(D.bones.handle[0] * 1000)]);

const defaults = b => {
  const d = Object.fromEntries(SL.filter(s => s[0] !== 'h').map(s => [s[0], s[4]]));
  const t = (D.defaults.thumb || {})[b];
  if (t) Object.assign(d, {T1x: t[0], T1z: t[1], T1y: t[2], T2: t[3], T3: t[4]});
  return d;
};
let body = localStorage.getItem('grip_body') || '1';
const vals = {};
for (const b of ['1', '6']) {
  vals[b] = Object.assign(defaults(b), JSON.parse(localStorage.getItem('grip_vals_' + b) || '{}'));
}

// --- scene
const view = document.getElementById('view');
const renderer = new THREE.WebGLRenderer({antialias: true});
renderer.setPixelRatio(devicePixelRatio);
view.appendChild(renderer.domElement);
const scene = new THREE.Scene();
scene.background = new THREE.Color(0x6f7680);
scene.add(new THREE.HemisphereLight(0xffffff, 0x445566, 1.6));
const sun = new THREE.DirectionalLight(0xffffff, 1.6); sun.position.set(1, 2, 1.5); scene.add(sun);
const sun2 = new THREE.DirectionalLight(0xffffff, 0.6); sun2.position.set(-1.5, 0.5, -1); scene.add(sun2);
const cam = new THREE.PerspectiveCamera(30, 1, 0.01, 20);
const orbit = new OrbitControls(cam, renderer.domElement);
orbit.addEventListener('change', draw);
function resize() {
  renderer.setSize(view.clientWidth, view.clientHeight);
  cam.aspect = view.clientWidth / view.clientHeight; cam.updateProjectionMatrix(); draw();
}
addEventListener('resize', resize);

const loader = new GLTFLoader();
const raw = s => Uint8Array.from(atob(s), c => c.charCodeAt(0)).buffer;
const parse = s => new Promise((ok, no) => loader.parse(raw(s), '', ok, no));
const norm = n => n.replace(/[^A-Za-z0-9]/g, '');
const people = {};
let stick, handle, handleR0;

async function load() {
  for (const b of ['1', '6']) {
    const g = await parse(D.glb[b]);
    const bones = {};
    g.scene.traverse(o => { if (o.isBone) bones[norm(o.name)] = o; o.frustumCulled = false; });
    const neutral = {};
    for (const [name, t] of Object.entries(D.bones[b].bones)) {
      const o = bones[norm(name)];
      if (!o) continue;
      o.position.fromArray(t.p); o.quaternion.fromArray(t.q); o.scale.fromArray(t.s);
      neutral[name] = o.quaternion.clone();
    }
    bones[norm('Wrist.R')].scale.setScalar(D.bones[b].hand);
    bones[norm('Wrist.L')].scale.setScalar(D.bones[b].hand);
    g.scene.visible = false;
    scene.add(g.scene);
    people[b] = {root: g.scene, bones, neutral, size: D.bones[b].size};
    armOut(people[b]);
  }
  const s = await parse(D.glb.stick);
  stick = s.scene;
  stick.traverse(o => { if (o.name === 'Handle' && !handle) handle = o; });
  handleR0 = D.bones.handle[0];
  stick.traverse(o => { if (o.isMesh) o.material = o.material.clone(); });
  scene.add(stick);
  for (const b of ['1', '6']) {   // first visit: the stick starts in the fist
    if (!localStorage.getItem('grip_vals_' + b)) { pick(b); autoPlace(); }
  }
  pick(localStorage.getItem('grip_body') || '1');
  setView('palm');
}

// The right arm held out in front and a little to the side, so the hand is clear of the body from every side.
// (Only the shoulder turns: the hand's own frame, and so the stick's place in it, doesn't change.)
function armOut(P) {
  P.root.updateMatrixWorld(true);
  const ua = P.bones[norm('UpperArm.R')], la = P.bones[norm('LowerArm.R')];
  const a = ua.getWorldPosition(new THREE.Vector3()), e = la.getWorldPosition(new THREE.Vector3());
  const front = new THREE.Vector3(0, 0, -1);
  const right = new THREE.Vector3(-1, 0, 0);   // flipped below if that's the left side
  if (right.dot(e.clone().sub(P.bones[norm('UpperArm.L')].getWorldPosition(new THREE.Vector3()))) < 0) right.negate();
  const want = front.clone().multiplyScalar(0.8).add(right.clone().multiplyScalar(0.45)).add(new THREE.Vector3(0, -0.35, 0)).normalize();
  const turn = new THREE.Quaternion().setFromUnitVectors(e.clone().sub(a).normalize(), want);
  const wq = ua.getWorldQuaternion(new THREE.Quaternion());
  const pq = ua.parent.getWorldQuaternion(new THREE.Quaternion());
  ua.quaternion.copy(pq.invert().multiply(turn.multiply(wq)));
  P.root.updateMatrixWorld(true);
}

const bone = n => people[body].bones[norm(n)];
const Q = (axis, a) => new THREE.Quaternion().setFromAxisAngle(axis, a);
const X = new THREE.Vector3(1, 0, 0), Y = new THREE.Vector3(0, 1, 0), Z = new THREE.Vector3(0, 0, 1);

function apply() {
  const v = vals[body], P = people[body];
  for (const f of FINGERS) {
    for (const j of [2, 3, 4]) {
      let q = Q(X, -v[f + j] * deg);
      if (j === 2) q = Q(Z, v[f + 's'] * deg).multiply(q);
      bone(`${f}${j}.R`).quaternion.copy(P.neutral[`${f}${j}.R`]).multiply(q);
    }
  }
  bone('Thumb1.R').quaternion.copy(P.neutral['Thumb1.R']).multiply(Q(X, v.T1x * deg)).multiply(Q(Z, v.T1z * deg)).multiply(Q(Y, v.T1y * deg));
  bone('Thumb2.R').quaternion.copy(P.neutral['Thumb2.R']).multiply(Q(X, -v.T2 * deg));
  bone('Thumb3.R').quaternion.copy(P.neutral['Thumb3.R']).multiply(Q(X, -v.T3 * deg));
  P.root.updateMatrixWorld(true);
  // The stick: the wrist's place and turn (its hand scale left out), then the offset in the wrist's frame.
  const w = bone('Wrist.R'), wp = new THREE.Vector3(), wq = new THREE.Quaternion(), ws = new THREE.Vector3();
  w.matrixWorld.decompose(wp, wq, ws);
  stick.position.copy(new THREE.Vector3(v.px, v.py, v.pz).multiplyScalar(0.001 * P.size).applyQuaternion(wq).add(wp));
  stick.quaternion.copy(wq).multiply(new THREE.Quaternion().setFromEuler(new THREE.Euler(v.rx * deg, v.ry * deg, v.rz * deg, 'XYZ')));
  stick.scale.setScalar(P.size);
  if (handle) { const k = v.hr / 1000 / handleR0; handle.scale.set(k, 1, k); }
  out();
  draw();
}

function draw() { if (stick) renderer.render(scene, cam); }

// The hand's own directions from its joints: along the fingers, across the knuckles (towards the thumb), out of the palm.
function handAxes() {
  people[body].root.updateMatrixWorld(true);
  const pos = n => bone(n).getWorldPosition(new THREE.Vector3());
  const wrist = pos('Wrist.R'), knuckles = pos('Middle2.R');
  const along = knuckles.clone().sub(wrist).normalize();
  const across = pos('Index2.R').sub(pos('Pinky2.R')); across.addScaledVector(along, -across.dot(along)).normalize();
  let palm = new THREE.Vector3().crossVectors(along, across);
  const tip = pos('Middle4.R').sub(knuckles);   // curled fingers point to the palm side
  if (palm.dot(tip) < 0) palm.negate();
  return {c: wrist.clone().lerp(knuckles, 0.75), along, across, palm};
}

let lastView = 'palm';
function setView(kind) {
  lastView = kind;
  const a = handAxes();
  const dirs = {palm: a.palm, back: a.palm.clone().negate(), thumb: a.across, pinky: a.across.clone().negate(), top: a.along};
  if (kind === 'arm') { orbit.target.copy(a.c); cam.position.copy(a.c).add(new THREE.Vector3(0.9, 0.3, -1.2)); }
  else {
    const d = dirs[kind].clone().normalize();
    if (kind === 'top') d.addScaledVector(a.palm, -0.15).normalize();
    orbit.target.copy(a.c); cam.position.copy(a.c).addScaledVector(d, 0.5);
  }
  orbit.update(); draw();
}

function pick(b) {
  body = b; localStorage.setItem('grip_body', b);
  for (const k in people) people[k].root.visible = k === b;
  document.getElementById('b1').classList.toggle('on', b === '1');
  document.getElementById('b6').classList.toggle('on', b === '6');
  build(); apply();
  setView(lastView);
}

function build() {
  const box = document.getElementById('sliders');
  box.innerHTML = '';
  for (const s of SL) {
    if (s[0] === 'h') { const h = document.createElement('h2'); h.textContent = s[1]; box.appendChild(h); continue; }
    const [k, label, lo, hi] = s;
    const row = document.createElement('div'); row.className = 'row';
    row.innerHTML = `<span>${label}</span><input type="range" min="${lo}" max="${hi}" step="1"><input type="number" step="1">`;
    const [r, n] = row.querySelectorAll('input');
    r.value = n.value = vals[body][k];
    const set = x => { vals[body][k] = +x; r.value = n.value = +x; save(); apply(); };
    r.oninput = () => set(r.value); n.onchange = () => set(n.value);
    box.appendChild(row);
  }
}

function save() { localStorage.setItem('grip_vals_' + body, JSON.stringify(vals[body])); }

// Puts the stick through the middle of the curled fingers, along the knuckle line (pinky -> index), screen towards the wrist side.
function autoPlace() {
  const P = people[body]; P.root.updateMatrixWorld(true);
  const pos = n => bone(n).getWorldPosition(new THREE.Vector3());
  const c = new THREE.Vector3(); let k = 0;
  for (const f of FINGERS) for (const j of [2, 3, 4]) { c.add(pos(`${f}${j}.R`)); k++; }
  c.divideScalar(k);
  const axis = pos('Index2.R').sub(pos('Pinky2.R')).normalize();
  const w = bone('Wrist.R'), wp = new THREE.Vector3(), wq = new THREE.Quaternion(), ws = new THREE.Vector3();
  w.matrixWorld.decompose(wp, wq, ws);
  const toWrist = wp.clone().sub(c); toWrist.addScaledVector(axis, -toWrist.dot(axis)).normalize();
  const xA = new THREE.Vector3().crossVectors(axis, toWrist);
  const m = new THREE.Matrix4().makeBasis(xA, axis, toWrist);
  const q = new THREE.Quaternion().setFromRotationMatrix(m);
  const local = wq.clone().invert().multiply(q);
  const e = new THREE.Euler().setFromQuaternion(local, 'XYZ');
  const off = c.sub(wp).applyQuaternion(wq.clone().invert()).multiplyScalar(1000 / P.size);
  Object.assign(vals[body], {px: Math.round(off.x), py: Math.round(off.y), pz: Math.round(off.z),
    rx: Math.round(e.x / deg), ry: Math.round(e.y / deg), rz: Math.round(e.z / deg)});
  save(); build(); apply();
}

function line(b) {
  const v = vals[b];
  const f = FINGERS.map(n => `${n} ${v[n + '2']},${v[n + '3']},${v[n + '4']},${v[n + 's']}`).join('; ');
  return `GRIP ${b === '1' ? 'man' : 'woman'}: ${f}; Thumb ${v.T1x},${v.T1z},${v.T1y},${v.T2},${v.T3}; ` +
    `stick ${v.px},${v.py},${v.pz} mm, ${v.rx},${v.ry},${v.rz} deg; handle ${v.hr} mm`;
}
function out() { document.getElementById('out').value = line('1') + '\n' + line('6'); }

document.getElementById('b1').onclick = () => pick('1');
document.getElementById('b6').onclick = () => pick('6');
document.getElementById('same').onclick = () => {
  const o = body === '1' ? '6' : '1'; vals[o] = Object.assign({}, vals[body]);
  localStorage.setItem('grip_vals_' + o, JSON.stringify(vals[o])); out();
};
document.getElementById('auto').onclick = autoPlace;
document.getElementById('reset').onclick = () => { vals[body] = defaults(body); autoPlace(); };
document.getElementById('ghost').onchange = e => {
  stick.traverse(o => { if (o.isMesh) { o.material.transparent = e.target.checked; o.material.opacity = e.target.checked ? 0.35 : 1; o.material.depthWrite = !e.target.checked; } });
  draw();
};
document.getElementById('copy').onclick = () => { navigator.clipboard.writeText(document.getElementById('out').value); };
for (const b of document.querySelectorAll('#views button')) b.onclick = () => setView(b.dataset.v);
window.gripDebug = () => {   // fingertip joints in the stick's own frame (mm), for checking the game against the page
  people[body].root.updateMatrixWorld(true); stick.updateMatrixWorld(true);
  const inv = stick.matrixWorld.clone().invert();
  return ['Index4.R', 'Pinky4.R', 'Thumb3.R', 'Middle2.R'].map(n => n + ' ' + bone(n).getWorldPosition(new THREE.Vector3()).applyMatrix4(inv).multiplyScalar(1000).toArray().map(x => x.toFixed(1)).join(','));
};
resize();
load().then(resize);
</script></body></html>
"""

OUT.write_text(HTML.replace("__DATA__", json.dumps(data)), encoding="utf-8")
print(OUT, round(OUT.stat().st_size / 1e6, 1), "MB")
