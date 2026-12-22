// Reparc strength floor: a baked gym, two lifters, five lifts.
import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { RGBELoader } from 'three/addons/loaders/RGBELoader.js';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';

// AgX keeps bright lamps soft; this adds the contrast and colour a graded film frame has.
THREE.ShaderChunk.tonemapping_pars_fragment = THREE.ShaderChunk.tonemapping_pars_fragment.replace('color = agxDefaultContrastApprox( color );', `color = agxDefaultContrastApprox( color );
  color = pow( max( color, vec3( 0. ) ), vec3( 1.22, 1.23, 1.20 ) ); { float l = dot( color, vec3( .2126, .7152, .0722 ) ); color = max( vec3( 0. ), l + 1.08 * ( color - l ) ); }`);
const $ = id => document.getElementById(id);
const LIFTS = [
  { id: 'squat', name: 'Back squat', prop: 'bar', view: [1.95, 1.35, 3.1], look: [0, .92, 0] },
  { id: 'deadlift', name: 'Deadlift', prop: 'bar', view: [2.15, 1.15, 3.0], look: [0, .82, .02] },
  { id: 'curl', name: 'Dumbbell curl', prop: 'db', view: [1.25, 1.42, 2.75], look: [0, 1.0, 0] },
  { id: 'press', name: 'Shoulder press', prop: 'db', view: [-1.3, 1.5, 3.2], look: [0, 1.18, 0] },
  { id: 'lunge', name: 'Reverse lunge', prop: 'db', view: [2.7, 1.2, 2.15], look: [0, .85, -.2] },
];
const LOAD = { man: { bar: '80 kg barbell', db: '16 kg dumbbells' }, woman: { bar: '40 kg barbell', db: '8 kg dumbbells' } };
const phone = matchMedia('(pointer:coarse)').matches;
const calm = matchMedia('(prefers-reduced-motion: reduce)').matches;
const state = { lift: 'squat', who: 'man', playing: !calm, speed: 1 };

// ------------------------------------------------------------ renderer
const renderer = new THREE.WebGLRenderer({ antialias: true, powerPreference: 'high-performance', preserveDrawingBuffer: false });
let ratio = Math.min(devicePixelRatio || 1, phone ? 2 : 2);
renderer.setPixelRatio(ratio);
renderer.toneMapping = THREE.AgXToneMapping;
renderer.toneMappingExposure = 1.55;
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFShadowMap;
$('view').append(renderer.domElement);
const scene = new THREE.Scene();
scene.background = new THREE.Color(0x141517);
const camera = new THREE.PerspectiveCamera(32, 1, .05, 40);
const orbit = new OrbitControls(camera, renderer.domElement);
Object.assign(orbit, { enableDamping: true, dampingFactor: .07, minDistance: .7, maxDistance: 4.6, maxPolarAngle: 1.62, enablePan: false, rotateSpeed: .8 });

// Ceiling key from the front left, low sun through the tall windows behind right, a thin cool edge from behind left.
const key = new THREE.DirectionalLight(0xfff0e0, 2.75); key.position.set(2.0, 3.3, 3.3);
key.castShadow = true; key.shadow.mapSize.set(2048, 2048); key.shadow.radius = 7; key.shadow.bias = -.0012; key.shadow.normalBias = .016;
Object.assign(key.shadow.camera, { left: -1.7, right: 1.7, top: 2.3, bottom: -1.3, near: 1, far: 8 });
const win = new THREE.DirectionalLight(0xff9a5c, 3.6); win.position.set(-3.6, 1.7, -1.5);
const rim = new THREE.DirectionalLight(0xc4d8ff, 1.7); rim.position.set(2.9, 2.6, -2.8);
const bounce = new THREE.HemisphereLight(0x7f8796, 0xc79a72, .8); // light coming back off the wooden platform
const fill = new THREE.DirectionalLight(0xffeadb, .5); // soft fill that travels with the camera
scene.add(key, win, rim, bounce, fill, key.target);

// ------------------------------------------------------------ shading
const live = { effort: { value: 0 }, sweat: { value: .5 } };
const patch = (m, f) => { m.onBeforeCompile = s => { s.uniforms.uEffort = live.effort; s.uniforms.uSweat = live.sweat; f(s); }; m.customProgramCacheKey = () => m.name + m.uuid; };
// Skin: light bleeds past the shadow edge, reddest last; ambient shade is warm, not grey; effort flushes the face and wets the brow.
const skinLight = THREE.ShaderChunk.lights_physical_pars_fragment.replace('vec3 irradiance = dotNL * directLight.color;', `vec3 irradiance = dotNL * directLight.color;
  { float ndl = dot( geometryNormal, directLight.direction ); vec3 wr = vec3( .36, .15, .08 );
    vec3 soft = clamp( ( vec3( ndl ) + wr ) / ( 1. + wr ), 0., 1. ); soft = soft * soft * ( 3. - 2. * soft ) * .4 + soft * .6;
    reflectedLight.directDiffuse += max( soft - vec3( dotNL ), vec3( 0. ) ) * directLight.color * BRDF_Lambert( material.diffuseColor ) * vec3( 1., .66, .52 ); }`);
function skinShader(m, head) {
  patch(m, s => {
    s.fragmentShader = s.fragmentShader.replace('#include <common>', '#include <common>\nuniform float uEffort, uSweat; float gSweat; float gAO;')
      .replace('#include <lights_physical_pars_fragment>', skinLight)
      .replace('#include <color_fragment>', `gAO = vColor.r; diffuseColor.rgb *= mix( vec3( 1. ), vec3( 1.02, .90, .87 ), ${head ? '.85' : '.35'} * uEffort );`)
      .replace('#include <roughnessmap_fragment>', `float roughnessFactor = roughness; { vec4 r4 = texture2D( roughnessMap, vRoughnessMapUv ); gSweat = r4.b * uSweat; roughnessFactor = mix( r4.g, max( .24, r4.g - .14 ), gSweat ); }`)
      .replace('#include <clearcoat_normal_fragment_maps>', '#include <clearcoat_normal_fragment_maps>\n#ifdef USE_CLEARCOAT\n clearcoatNormal = normalize( mix( clearcoatNormal, normal, .55 ) );\n#endif')
      .replace('#include <lights_physical_fragment>', '#include <lights_physical_fragment>\n material.clearcoat = clamp( .02 + .34 * gSweat, 0., 1. ); material.clearcoatRoughness = mix( .45, .24, gSweat );')
      .replace('#include <aomap_fragment>', `{ vec3 ao = pow( vec3( gAO ), vec3( .86, 1.04, 1.10 ) ); reflectedLight.indirectDiffuse *= ao; reflectedLight.indirectSpecular *= gAO * gAO; reflectedLight.directDiffuse *= mix( vec3( 1. ), ao, .55 ); reflectedLight.directSpecular *= mix( 1., gAO, .8 );\n#ifdef USE_CLEARCOAT\n clearcoatSpecularIndirect *= gAO * gAO; clearcoatSpecularDirect *= gAO;\n#endif\n }`);
  });
}
// Hair: two highlights that run across the strand (a sharp pale one, a wide tinted one), light through the edge, dark roots.
const hairLight = THREE.ShaderChunk.lights_physical_pars_fragment.replace('reflectedLight.directSpecular += irradiance * BRDF_GGX', `{ vec3 H = normalize( directLight.direction + geometryViewDir ), L = directLight.direction;
    float sh = ( gTone - .5 ) * .22; vec3 t1 = normalize( gT + geometryNormal * ( .09 + sh ) ), t2 = normalize( gT + geometryNormal * ( -.13 + sh ) );
    float a1 = dot( t1, H ), a2 = dot( t2, H ), tl = dot( gT, L ); float s1 = pow( sqrt( max( 0., 1. - a1 * a1 ) ), 160. ), s2 = pow( sqrt( max( 0., 1. - a2 * a2 ) ), 22. );
    float wr = clamp( ( dot( geometryNormal, L ) + .35 ) / 1.35, 0., 1. ); vec3 tint = pow( material.diffuseColor, vec3( .55 ) );
    float back = pow( clamp( dot( -geometryViewDir, L ), 0., 1. ), 6. );
    reflectedLight.directSpecular += directLight.color * wr * gAO * ( vec3( .022 ) * s1 + tint * .085 * s2 ); reflectedLight.directSpecular += directLight.color * tint * back * .10 * gAO;
    reflectedLight.directDiffuse += directLight.color * material.diffuseColor * ( .24 * sqrt( max( 0., 1. - tl * tl ) ) * wr ) * gAO; }
  reflectedLight.directSpecular += 0. * irradiance * BRDF_GGX`).replace('reflectedLight.directDiffuse += irradiance * BRDF_Lambert( material.diffuseColor );', '');
function hairShader(m, root) {
  patch(m, s => {
    s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nattribute vec4 tangent; varying vec3 vStrand; varying float vAlong;')
      .replace('#include <skinnormal_vertex>', `#include <skinnormal_vertex>\n vec3 strand = tangent.xyz;\n#ifdef USE_SKINNING\n strand = ( skinMatrix * vec4( strand, 0. ) ).xyz;\n#endif\n vStrand = normalize( normalMatrix * strand ); vAlong = uv.y;`);
    s.fragmentShader = s.fragmentShader.replace('#include <common>', '#include <common>\nvarying vec3 vStrand; varying float vAlong; vec3 gT; float gTone, gAO;')
      .replace('#include <lights_physical_pars_fragment>', hairLight)
      .replace('#include <color_fragment>', `gTone = vColor.r; gAO = ${root ? 'mix( .38, 1., smoothstep( 0., .45, vAlong ) )' : '.45'} * ( .55 + .45 * diffuseColor.r / max( diffuse.r, .0001 ) ); diffuseColor.rgb = diffuse * ( .55 + .95 * gTone );`)
      .replace('#include <normal_fragment_begin>', '#include <normal_fragment_begin>\n gT = normalize( vStrand ); normal = normalize( normal - gT * dot( normal, gT ) );')
      .replace('#include <aomap_fragment>', 'reflectedLight.indirectDiffuse *= gAO; reflectedLight.indirectSpecular *= .10 * gAO;');
  });
}
// Cloth: the weave is drawn in rest space on three axes, so it never stretches at a seam; soft fuzz at grazing angles.
function clothShader(m, kind, hem, lift = 0) {
  patch(m, s => {
    // the outer layer wins by a few millimetres, so nothing under it can poke through
    if (lift) s.vertexShader = s.vertexShader.replace('#include <project_vertex>', `#include <project_vertex>
 { vec4 q = projectionMatrix * vec4( mvPosition.xy, mvPosition.z + ${lift.toFixed(4)} * smoothstep( .0, .35, normalize( transformedNormal ).z ), 1. ); gl_Position.z = q.z / q.w * gl_Position.w; }`);
    s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nvarying vec3 vRest, vRestN;').replace('#include <begin_vertex>', '#include <begin_vertex>\nvRest = position; vRestN = normal;');
    s.fragmentShader = s.fragmentShader.replace('#include <common>', `#include <common>
      varying vec3 vRest, vRestN; float gAO, gH;
      float hs( vec2 p ) { return fract( sin( dot( p, vec2( 127.1, 311.7 ) ) ) * 43758.5453 ); }
      float ns( vec2 p ) { vec2 i = floor( p ), f = fract( p ); f = f * f * ( 3. - 2. * f ); return mix( mix( hs( i ), hs( i + vec2( 1., 0. ) ), f.x ), mix( hs( i + vec2( 0., 1. ) ), hs( i + vec2( 1. ) ), f.x ), f.y ); }
      float weave( vec2 p ) { ${{ knit: 'vec2 q = p * vec2( 900., 620. ); float c = abs( fract( q.x ) - .5 ) * 2.; return .7 * ( 1. - abs( fract( q.y + c * .55 ) - .5 ) * 2. ) * ( 1. - .5 * c * c );', rib: 'return .9 * ( .5 + .5 * cos( p.x * 2100. ) );', woven: 'vec2 q = p * 760.; float a = sin( q.x * 3.1416 ) * sin( q.y * 3.1416 ); return .4 + .45 * a;', smooth: 'vec2 q = p * vec2( 1500., 900. ); return .5 + .25 * sin( q.x * 3.1416 ) * ( .6 + .4 * sin( q.y * 3.1416 ) );' }[kind]} }`)
      .replace('#include <color_fragment>', `gAO = vColor.r; { vec3 w = pow( abs( normalize( vRestN ) ), vec3( 5. ) ); w /= w.x + w.y + w.z; float px = length( fwidth( vRest ) ); float fade = 1. - smoothstep( .00025, .0011, px );
        gH = ( weave( vRest.zy ) * w.x + weave( vRest.xz ) * w.y + weave( vRest.xy ) * w.z ) * fade; float mot = ns( vRest.xy * 900. + vRest.z * 500. ) * .5 + ns( vRest.xy * 260. + vRest.z * 260. ) * .5;
        diffuseColor.rgb *= mix( 1., .72 + .56 * gH, fade * .8 ); diffuseColor.rgb *= ${kind === 'knit' ? '.80 + .40 * mot' : '.94 + .12 * mot'}; }`)
      .replace('#include <normal_fragment_maps>', `{ vec3 dx = dFdx( - vViewPosition ), dy = dFdy( - vViewPosition ); float hx = dFdx( gH ), hy = dFdy( gH ); vec3 r1 = cross( dy, normal ), r2 = cross( normal, dx ); float det = dot( dx, r1 ); vec3 g = sign( det ) * ( hx * r1 + hy * r2 ); normal = normalize( abs( det ) * normal - g * ${kind === 'smooth' ? '.00012' : '.00030'} ); }`)
      .replace('#include <aomap_fragment>', '{ float ao = mix( gAO, 1., .12 ); reflectedLight.indirectDiffuse *= ao; reflectedLight.indirectSpecular *= ao; reflectedLight.directDiffuse *= mix( 1., ao, .5 ); sheenSpecularDirect *= ao; sheenSpecularIndirect *= ao; }');
  });
}
function plainShader(m) { patch(m, s => { s.fragmentShader = s.fragmentShader.replace('#include <common>', '#include <common>\nfloat gAO;').replace('#include <color_fragment>', 'gAO = vColor.r;').replace('#include <aomap_fragment>', 'reflectedLight.indirectDiffuse *= gAO; reflectedLight.indirectSpecular *= gAO; reflectedLight.directDiffuse *= mix( 1., gAO, .75 ); reflectedLight.directSpecular *= mix( 1., gAO, .75 );'); }); }
function dress(root, who) {
  const man = who === 'man', soft = [];
  root.traverse(o => {
    if (!o.isMesh) return;
    o.castShadow = o.receiveShadow = true; o.frustumCulled = false;
    const a = o.material, n = a.name, p = { name: who + n, map: a.map, color: a.color, vertexColors: true, side: a.side };
    if (a.map) a.map.anisotropy = 8;
    if (n.startsWith('skin')) { o.material = new THREE.MeshPhysicalMaterial({ ...p, normalMap: a.normalMap, normalScale: new THREE.Vector2(1, 1), roughnessMap: a.roughnessMap, roughness: 1, specularIntensity: .62, clearcoat: .05, clearcoatRoughness: .3, envMapIntensity: .85 }); a.normalMap.anisotropy = 8; skinShader(o.material, n === 'skin_head'); }
    else if (n === 'hair' || n === 'hair_fine' || n === 'lash') {
      o.material = new THREE.MeshStandardMaterial({ ...p, roughness: .6, alphaTest: n === 'hair' ? .30 : .18, alphaToCoverage: true, side: THREE.DoubleSide, envMapIntensity: .55 }); hairShader(o.material, n === 'hair'); if (n !== 'hair') o.castShadow = false; if (n === 'hair') soft.push(o);
    }
    else if (n === 'cornea') { o.material = new THREE.MeshPhysicalMaterial({ color: 0x000000, roughness: .04, transparent: true, opacity: 1, blending: THREE.AdditiveBlending, depthWrite: false, envMapIntensity: 1.1, specularIntensity: 1 }); o.castShadow = o.receiveShadow = false; o.renderOrder = 3; }
    else if (n === 'eye' || n === 'teeth' || n === 'tongue') { o.material = new THREE.MeshStandardMaterial({ ...p, roughness: n === 'eye' ? .5 : .28, envMapIntensity: n === 'eye' ? .55 : .5 }); plainShader(o.material); o.castShadow = false; }
    else if (n.startsWith('shoe') || n === 'tie') { o.material = new THREE.MeshStandardMaterial({ ...p, roughness: n === 'shoe_sole' ? .62 : .9, envMapIntensity: .8, side: n === 'shoe_tongue' ? THREE.DoubleSide : THREE.FrontSide }); if (n === 'shoe_sole' || n === 'tie') plainShader(o.material); else clothShader(o.material = new THREE.MeshPhysicalMaterial({ ...p, roughness: .9, sheen: .3, sheenRoughness: .6, sheenColor: new THREE.Color(.5, .5, .5) }), 'knit'); }
    else { const hem = n.endsWith('_hem'), b = n.replace('_hem', ''); o.material = new THREE.MeshPhysicalMaterial({ ...p, roughness: b === 'bottom' && !man ? .60 : .86, sheen: man ? .35 : .5, sheenRoughness: .55, sheenColor: a.color.clone().lerp(new THREE.Color(1, 1, 1), .3), side: THREE.DoubleSide, specularIntensity: .5 }); clothShader(o.material, hem || b === 'sock' ? 'rib' : man ? (b === 'top' ? 'knit' : 'woven') : 'smooth', hem, (b === 'top' ? .014 : b === 'bottom' ? .006 : .003) + (hem ? .001 : 0)); }
  });
  // the shapes' normals are stored in a byte each; the scale travels with the mesh
  root.traverse(o => { const g = o.geometry?.morphAttributes?.normal; if (g && !g[0].scaled) for (const [j, x] of [...g].entries()) { const k = o.userData.ns[j], f = new Float32Array(x.count * 3); for (let i = 0; i < x.count; i++) { f[i * 3] = x.getX(i) * k; f[i * 3 + 1] = x.getY(i) * k; f[i * 3 + 2] = x.getZ(i) * k; } const y = new THREE.BufferAttribute(f, 3); y.scaled = true; g[g.indexOf(x)] = y; } });
}

// ------------------------------------------------------------ loading
const loader = new GLTFLoader();
loader.register(p => { p.textureLoader = new THREE.TextureLoader(p.options.manager); return { name: 'IMG_TEXTURES' }; }); // <img> decoding works under the page's rules
const bytes = {}; let known = {};
async function get(url, tag) {
  const r = await fetch(url); if (!r.ok) throw new Error(url + ' ' + r.status);
  const rd = r.body.getReader(), parts = []; let n = 0;
  for (;;) { const { done, value } = await rd.read(); if (done) break; parts.push(value); n += value.length; bytes[url] = n; progress(); }
  const out = new Uint8Array(n); let o = 0; for (const p of parts) { out.set(p, o); o += p.length; } return out.buffer;
}
let ready = false, want = 0;
function progress() { if (ready) return; const n = Object.values(bytes).reduce((a, b) => a + b, 0); $('load').textContent = `Loading ${(n / 1e6).toFixed(1)} of ${(want / 1e6).toFixed(0)} MB`; }
const glb = async url => loader.parseAsync(await get(url), '');
const tex = url => new Promise((ok, no) => new THREE.TextureLoader().load(url, t => { t.colorSpace = THREE.SRGBColorSpace; t.flipY = false; t.anisotropy = 8; ok(t); }, undefined, no));

const people = {}, gear = {};
async function person(who) {
  if (people[who]) return people[who];
  return people[who] = (async () => {
    const g = await glb(`./${who}.glb`); dress(g.scene, who); g.scene.visible = false; scene.add(g.scene);
    const mixer = new THREE.AnimationMixer(g.scene), act = {}; for (const c of g.animations) act[c.name] = mixer.clipAction(c);
    const grip = {}; g.scene.traverse(o => { if (o.name.startsWith('grip_')) grip[o.name] = o; });
    return { root: g.scene, mixer, act, grip, effort: g.parser.json.extras.effort };
  })();
}
async function room() {
  await Promise.all(['floor', 'deck', 'wall', 'side', 'kit'].map(async k => {
    const [g, t] = await Promise.all([glb(`./room_${k}.glb`), tex(`./room_${k}.webp`)]);
    g.scene.traverse(o => {
      if (!o.isMesh) return;
      if (/light/.test(o.name) || /light/.test(o.parent?.name || '')) { const n = o.material.name; if (n === 'sky') { o.visible = false; return; } o.material = new THREE.MeshBasicMaterial({ color: n === 'panel.001' ? new THREE.Color(9, 5.2, 2.5) : new THREE.Color(7, 6.6, 6) }); return; }
      o.material = new THREE.MeshBasicMaterial({ map: t, color: new THREE.Color().setScalar(1) }); o.material.name = k;
    });
    scene.add(g.scene);
  }));
  // The skyline stands well outside the glass, so it slides behind the window frames as the camera moves.
  const s = await tex('./sky.webp'); s.flipY = true; s.needsUpdate = true;
  const sky = new THREE.Mesh(new THREE.PlaneGeometry(34, 17), new THREE.MeshBasicMaterial({ map: s, color: new THREE.Color().setScalar(1.9) })); sky.position.set(-14, 3.4, 1); sky.rotation.y = Math.PI / 2; scene.add(sky);
  // The lifter's own shadow on the baked floor: a soft shaped one from the key light and a contact pool from the ceiling.
  const sh = new THREE.Mesh(new THREE.PlaneGeometry(6, 6), new THREE.ShadowMaterial({ opacity: .42 })); sh.rotation.x = -Math.PI / 2; sh.position.y = .0015; sh.receiveShadow = true; scene.add(sh);
}
// Soft contact shadows under the feet and plates.
const blob = (() => { const c = document.createElement('canvas'); c.width = c.height = 128; const g = c.getContext('2d'), r = g.createRadialGradient(64, 64, 4, 64, 64, 62); r.addColorStop(0, 'rgba(0,0,0,.95)'); r.addColorStop(.45, 'rgba(0,0,0,.5)'); r.addColorStop(1, 'rgba(0,0,0,0)'); g.fillStyle = r; g.fillRect(0, 0, 128, 128); return new THREE.CanvasTexture(c); })();
const pools = Array.from({ length: 5 }, () => { const m = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), new THREE.MeshBasicMaterial({ map: blob, transparent: true, depthWrite: false, toneMapped: false })); m.rotation.x = -Math.PI / 2; m.renderOrder = 1; m.visible = false; scene.add(m); return m; });

// ------------------------------------------------------------ the set
const v0 = new THREE.Vector3(), v1 = new THREE.Vector3(), ax = new THREE.Vector3(), q0 = new THREE.Quaternion(), X = new THREE.Vector3(1, 0, 0);
let cur = null, bars = {}, roll = 0;
function place(p, w) {
  const lift = LIFTS.find(l => l.id === state.lift);
  for (const o of Object.values(gear)) o.visible = false;
  if (lift.prop === 'bar') {
    const b = gear['bar_' + w]; b.visible = true;
    p.grip.grip_bar_L.getWorldPosition(v0); p.grip.grip_bar_R.getWorldPosition(v1);
    ax.subVectors(v0, v1).normalize(); b.position.addVectors(v0, v1).multiplyScalar(.5); b.quaternion.setFromUnitVectors(X, ax);
  } else for (const s of ['L', 'R']) { const d = gear[`db_${w}_${s}`]; d.visible = true; const g = p.grip['grip_db_' + s]; g.getWorldPosition(d.position); g.getWorldQuaternion(d.quaternion); }
  let i = 0;
  for (const s of ['L', 'R']) { const f = p.root.getObjectByName('foot_' + s), t = p.root.getObjectByName('toe_' + s); f.getWorldPosition(v0); t.getWorldPosition(v1); const m = pools[i++], lift = Math.max(0, v1.y - .05); m.visible = true; m.position.set((v0.x + v1.x) / 2, .003, (v0.z + v1.z) / 2 + .01); m.scale.set(.19, .40, 1); m.rotation.z = Math.atan2(v1.x - v0.x, v1.z - v0.z); m.material.opacity = .8 * Math.max(0, 1 - lift * 9) * (v0.y > .2 ? .55 : 1); }
  for (const s of [1, -1]) { const m = pools[i++]; m.visible = lift.prop === 'bar'; if (m.visible) { const b = gear['bar_' + w]; v0.set(s * .735, 0, 0).applyQuaternion(b.quaternion).add(b.position); const h = v0.y - .225; m.position.set(v0.x, .003, v0.z); m.scale.set(.2 + h * .3, .34 + h * .4, 1); m.material.opacity = .85 * Math.exp(-h * 7); m.visible = h < .6; } }
}
// the camera never leaves the room
function inside() { const p = camera.position; p.set(Math.min(4.1, Math.max(-4.1, p.x)), Math.min(2.75, Math.max(.12, p.y)), Math.min(4.3, Math.max(-3.1, p.z))); camera.lookAt(orbit.target); fill.position.copy(p).sub(orbit.target).add(v0.set(0, -.35, 0)); }
let busy = 0;
async function show(lift, who, moveCam = true) {
  const n = ++busy; state.lift = lift; state.who = who; ui();
  const p = await person(who); if (n !== busy) return;
  if (cur && cur !== p) cur.root.visible = false;
  p.root.visible = true; const a = p.act[lift];
  for (const x of Object.values(p.act)) if (x !== a) x.stop();
  a.reset().play(); cur = p; cur.a = a; p.mixer.update(0); aim(moveCam); ui();
}
let glide = null;
function aim(now) {
  const l = LIFTS.find(x => x.id === state.lift), k = state.who === 'woman' ? .93 : 1, asp = camera.aspect, far = asp < .8 ? 1.2 : 1.2, low = asp > 1.1 ? .10 : .04;
  const to = new THREE.Vector3(...l.look).multiplyScalar(k); to.y -= low; const pos = new THREE.Vector3(...l.view).sub(new THREE.Vector3(...l.look)).multiplyScalar(k * far * (l.prop === 'bar' && asp < 1 ? 1.12 : 1)).add(to);
  orbit.maxDistance = Math.max(4.6, pos.distanceTo(to) + .2);
  if (now === 'cut' || calm) { orbit.target.copy(to); camera.position.copy(pos); orbit.update(); } else glide = { t: 0, p0: camera.position.clone(), p1: pos, l0: orbit.target.clone(), l1: to };
}
orbit.addEventListener('start', () => { glide = null; });

// ------------------------------------------------------------ controls
$('lifts').innerHTML = LIFTS.map(l => `<button data-l="${l.id}" aria-pressed="false">${l.name}</button>`).join('');
const ICON = { play: '<svg viewBox="0 0 20 20" aria-hidden="true"><path d="M5 3l12 7-12 7z"/></svg>', pause: '<svg viewBox="0 0 20 20" aria-hidden="true"><path d="M4 3h4v14H4zM12 3h4v14h-4z"/></svg>' };
function ui() {
  const l = LIFTS.find(x => x.id === state.lift); $('name').textContent = l.name; if (ready) $('load').textContent = LOAD[state.who][l.prop];
  document.querySelectorAll('[data-l]').forEach(b => b.setAttribute('aria-pressed', b.dataset.l === state.lift)); document.querySelectorAll('[data-w]').forEach(b => b.setAttribute('aria-pressed', b.dataset.w === state.who));
  $('play').innerHTML = state.playing ? ICON.pause : ICON.play; $('play').setAttribute('aria-label', state.playing ? 'Pause' : 'Play'); $('slow').textContent = state.speed === 1 ? '1×' : '¼×'.replace('¼', state.speed === .5 ? '½' : '¼'); $('slow').setAttribute('aria-pressed', state.speed !== 1);
}
$('lifts').onclick = e => { const b = e.target.closest('[data-l]'); if (b) { show(b.dataset.l, state.who); b.scrollIntoView({ inline: 'center', block: 'nearest', behavior: calm ? 'auto' : 'smooth' }); } };
$('who').onclick = e => { const b = e.target.closest('[data-w]'); if (b) { if (!ready) return; $('load').textContent = 'Loading'; show(state.lift, b.dataset.w); } };
$('play').onclick = () => { state.playing = !state.playing; ui(); };
$('slow').onclick = () => { state.speed = state.speed === 1 ? .5 : state.speed === .5 ? .25 : 1; ui(); };
$('time').oninput = e => { state.playing = false; if (cur) { cur.a.time = e.target.value / 1000 * cur.a.getClip().duration; cur.mixer.update(0); } ui(); };
addEventListener('keydown', e => { if (e.target.tagName === 'INPUT' || e.target.tagName === 'BUTTON') return; if (e.key === ' ') { e.preventDefault(); $('play').click(); } });

// ------------------------------------------------------------ frame loop
function size() { const w = innerWidth, h = innerHeight; renderer.setSize(w, h, false); camera.aspect = w / h; camera.fov = w / h < .8 ? 47 : 32; camera.updateProjectionMatrix(); }
addEventListener('resize', () => { size(); });
let last = 0, slowFrames = 0, frames = 0, acc = 0;
function frame(t) {
  requestAnimationFrame(frame); const dt = Math.min(.05, (t - last) / 1000 || 0); last = t; if (!ready || window.__hold) return;
  if (state.playing) cur.mixer.update(dt * state.speed);
  if (document.activeElement !== $('time') || state.playing) $('time').value = cur.a.time / cur.a.getClip().duration * 1000;
  if (glide) { glide.t = Math.min(1, glide.t + dt / 1.1); const e = glide.t < .5 ? 4 * glide.t ** 3 : 1 - (-2 * glide.t + 2) ** 3 / 2; camera.position.lerpVectors(glide.p0, glide.p1, e); orbit.target.lerpVectors(glide.l0, glide.l1, e); if (glide.t === 1) glide = null; }
  orbit.update(); inside(); draw();
  acc += dt; if (++frames === 60) { if (acc / 60 > .030 && ratio > 1 && state.playing) { ratio = Math.max(1, ratio - .25); renderer.setPixelRatio(ratio); size(); } frames = acc = 0; }
}
function draw() { const e = cur.effort[state.lift]; live.effort.value = e[Math.min(e.length - 1, Math.floor(cur.a.time * 30))]; cur.root.updateMatrixWorld(true); place(cur, state.who); renderer.render(scene, camera); }

async function boot() {
  want = 35.0e6; size();
  const pm = new THREE.PMREMGenerator(renderer);
  const env = new RGBELoader().parse(await get('./env.hdr')); const et = new THREE.DataTexture(env.data, env.width, env.height, THREE.RGBAFormat, env.type); et.mapping = THREE.EquirectangularReflectionMapping; et.minFilter = et.magFilter = THREE.LinearFilter; et.flipY = true; et.needsUpdate = true;
  scene.environment = pm.fromEquirectangular(et).texture; scene.environmentIntensity = .50;
  const [g] = await Promise.all([glb('./gear.glb'), room(), person(state.who)]);
  g.scene.traverse(o => { if (o.isMesh) { o.castShadow = o.receiveShadow = true; o.frustumCulled = false; if (o.material.name === 'rubber') { o.material.roughness = .66; o.material.color.setRGB(.030, .030, .032); } } });
  for (const c of [...g.scene.children]) { if (c.name.startsWith('db_')) { gear[c.name + '_L'] = c; const d = c.clone(); gear[c.name + '_R'] = d; } else gear[c.name] = c; }
  for (const o of Object.values(gear)) { o.visible = false; scene.add(o); }
  ready = true; await show(state.lift, state.who, 'cut'); person('woman').catch(() => {}); 
}
requestAnimationFrame(frame);
boot().catch(e => { console.error(e); $('load').textContent = 'The gym did not load. Reload the page to try again.'; });
// test hooks: jump to a lifter, lift, time and camera, then draw once
window.__lab = { async at(who, lift, u, cam, look) { window.__hold = true; await show(lift, who, 'cut'); cur.a.time = u * cur.a.getClip().duration; cur.mixer.update(0); if (cam) { camera.position.set(...cam); orbit.target.set(...look); orbit.update(); } inside(); draw(); return true; }, ready: () => ready, THREE, scene, camera, renderer, get cur() { return cur; } };
