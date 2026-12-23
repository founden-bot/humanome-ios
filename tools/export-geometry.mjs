/**
 * The site's anatomy models (apps/app/public/models/anatomy/z-*.glb) as the app's own geometry files.
 *
 * One file per system, read by HumanomeApp/Body/BodyGeometry.swift. Every part keeps the raw model name that is its
 * key everywhere on the site, and its colour comes from the site's colorForZ, so a part is the same thing in both.
 *
 * FORMAT (little endian)
 *   "HMN1", uint32 header length, header JSON (utf8, padded to 4), then the packed streams.
 *   header.parts[i] = { k: raw name, c: colour, b: [minx,miny,minz,maxx,maxy,maxz] metres, v: vertex count,
 *                       n: index count, w: 2|4 bytes per index, o: offset from the end of the header }
 *   per part: positions uint16 x3 (quantised to b) padded to 4 | normals int8 x3 + pad | indices, padded to 4
 *
 * Run: node ios/tools/export-geometry.mjs <out dir>   (needs apps/app/node_modules)
 */
import { createRequire } from "node:module";
import { mkdirSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { APP as app, site } from "./site-modules.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const require = createRequire(join(app, "package.json"));
const load = async (id) => import(pathToFileURL(require.resolve(id)).href);
const { NodeIO } = await load("@gltf-transform/core");
const { ALL_EXTENSIONS } = await load("@gltf-transform/extensions");
const { MeshoptDecoder } = await load("meshoptimizer");
const { sideTwinKey } = await site("src/lib/atlas/descriptions.ts");
const { colorForZ, isJunkName, isEnvelopeStructure } = await site("src/lib/atlas/z-systems.ts");

const out = resolve(process.argv[2] ?? join(here, "../Generated/Models"));
mkdirSync(out, { recursive: true });
await MeshoptDecoder.ready;
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS).registerDependencies({ "meshopt.decoder": MeshoptDecoder });

const pad4 = (n) => (n + 3) & ~3;
const only = process.argv[3]?.split(",");
for (const system of ["skeleton", "organs", "muscular", "cardiovascular", "nervous", "skin"]) {
  if (only && !only.includes(system)) continue;
  const doc = await io.read(join(app, `public/models/anatomy/z-${system}.glb`));
  const groups = new Map();
  let unnamed = 0;
  for (const node of doc.getRoot().listNodes()) {
    const mesh = node.getMesh();
    if (!mesh) continue;
    // The scene's own rule (OrganismScene buildLayer): the real name is baked into extras (aName), a child mesh takes
    // its parent's, and a mirrored copy the model files under the other side's name is the side it is drawn on.
    const raw = node.getExtras()?.aName || node.getParentNode()?.getExtras()?.aName || node.getName() || "";
    if (!raw || isJunkName(raw)) {
      unnamed++;
      continue;
    }
    const m = node.getWorldMatrix();
    const flip =
      m[0] * (m[5] * m[10] - m[6] * m[9]) - m[4] * (m[1] * m[10] - m[2] * m[9]) + m[8] * (m[1] * m[6] - m[2] * m[5]) < 0;
    const name = sideTwinKey(raw, flip) ?? raw;
    // Inverse transpose of the upper 3x3, for normals: the cofactor matrix, row by row (its scale is normalised away).
    // Its transpose would turn the normals of a rotated node the wrong way, so tops are lit as undersides.
    const c = [
      m[5] * m[10] - m[6] * m[9], m[2] * m[9] - m[1] * m[10], m[1] * m[6] - m[2] * m[5],
      m[6] * m[8] - m[4] * m[10], m[0] * m[10] - m[2] * m[8], m[2] * m[4] - m[0] * m[6],
      m[4] * m[9] - m[5] * m[8], m[1] * m[8] - m[0] * m[9], m[0] * m[5] - m[1] * m[4],
    ];
    const g = groups.get(name) ?? { pos: [], nor: [], idx: [] };
    for (const prim of mesh.listPrimitives()) {
      if (prim.getMode() !== 4) continue;
      const P = prim.getAttribute("POSITION");
      const N = prim.getAttribute("NORMAL");
      const I = prim.getIndices();
      const base = g.pos.length / 3;
      const p = [0, 0, 0];
      const q = [0, 0, 1];
      for (let i = 0; i < P.getCount(); i++) {
        P.getElement(i, p);
        g.pos.push(
          m[0] * p[0] + m[4] * p[1] + m[8] * p[2] + m[12],
          m[1] * p[0] + m[5] * p[1] + m[9] * p[2] + m[13],
          m[2] * p[0] + m[6] * p[1] + m[10] * p[2] + m[14],
        );
        if (N) N.getElement(i, q);
        let x = c[0] * q[0] + c[1] * q[1] + c[2] * q[2];
        let y = c[3] * q[0] + c[4] * q[1] + c[5] * q[2];
        let z = c[6] * q[0] + c[7] * q[1] + c[8] * q[2];
        const l = Math.hypot(x, y, z) || 1;
        const s = flip ? -1 : 1;
        g.nor.push((s * x) / l, (s * y) / l, (s * z) / l);
      }
      const n = I ? I.getCount() : P.getCount();
      const at = (k) => base + (I ? I.getScalar(k) : k);
      for (let k = 0; k + 2 < n; k += 3) {
        if (flip) g.idx.push(at(k), at(k + 2), at(k + 1));
        else g.idx.push(at(k), at(k + 1), at(k + 2));
      }
    }
    if (g.idx.length) groups.set(name, g);
  }
  const parts = [];
  const chunks = [];
  let offset = 0;
  let tris = 0;
  for (const [k, g] of groups) {
    const v = g.pos.length / 3;
    const b = [Infinity, Infinity, Infinity, -Infinity, -Infinity, -Infinity];
    for (let i = 0; i < v; i++)
      for (let a = 0; a < 3; a++) {
        b[a] = Math.min(b[a], g.pos[i * 3 + a]);
        b[a + 3] = Math.max(b[a + 3], g.pos[i * 3 + a]);
      }
    const w = v > 65535 ? 4 : 2;
    const pLen = pad4(v * 6);
    const nLen = v * 4;
    const iLen = pad4(g.idx.length * w);
    const buf = Buffer.alloc(pLen + nLen + iLen);
    for (let i = 0; i < v; i++) {
      for (let a = 0; a < 3; a++) {
        const span = b[a + 3] - b[a] || 1;
        buf.writeUInt16LE(Math.round(((g.pos[i * 3 + a] - b[a]) / span) * 65535), i * 6 + a * 2);
        buf.writeInt8(Math.round(Math.max(-1, Math.min(1, g.nor[i * 3 + a])) * 127), pLen + i * 4 + a);
      }
    }
    for (let i = 0; i < g.idx.length; i++) {
      if (w === 4) buf.writeUInt32LE(g.idx[i], pLen + nLen + i * 4);
      else buf.writeUInt16LE(g.idx[i], pLen + nLen + i * 2);
    }
    parts.push({
      k,
      c: colorForZ(system, k),
      b: b.map((x) => Math.round(x * 1e6) / 1e6),
      v,
      n: g.idx.length,
      w,
      o: offset,
      ...(isEnvelopeStructure(system, k) ? { e: 1 } : {}),
    });
    chunks.push(buf);
    offset += buf.length;
    tris += g.idx.length / 3;
  }
  const json = Buffer.from(JSON.stringify({ system, parts }), "utf8");
  const header = Buffer.alloc(pad4(json.length), 0x20);
  json.copy(header);
  const head = Buffer.alloc(8);
  head.write("HMN1", 0, "ascii");
  head.writeUInt32LE(header.length, 4);
  writeFileSync(join(out, `${system}.hmn`), Buffer.concat([head, header, ...chunks]));
  console.log(system, "skipped", unnamed, "parts", parts.length, "triangles", tris, "MB", ((offset + header.length) / 1e6).toFixed(1));
}
