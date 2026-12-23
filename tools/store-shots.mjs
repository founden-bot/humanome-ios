/**
 * The App Store pictures: the app's own screens (taken by UITests on Apple's simulators) under one line each, at the
 * exact sizes App Store Connect takes. Usage: node store-shots.mjs <folder of screens> <iphone|ipad> <out folder> [<language>]
 */
import { createRequire } from "node:module";
import { existsSync, mkdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { APP } from "./site-modules.mjs";
import { captions, fitting } from "../store/captions.mjs";
const sharp = createRequire(join(APP, "package.json"))("sharp");
const [dir, kind, out, language = "en"] = process.argv.slice(2);
mkdirSync(out, { recursive: true });
const atlas = JSON.parse(readFileSync(new URL("../Generated/Data/atlas.json", import.meta.url)));
const SIZE = { iphone: [1320, 2868], ipad: [2064, 2752] }[kind];
// What each picture shows, said once above it, in its language. Counts come from the app's own data.
const said = captions(language, atlas);
const SHOTS = ["01-body", "06-tutor", "14-muscles", "08-name-it", "15-nerves", "04-part"].map((name, i) => [name, ...said[i]]);
const esc = (s) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;");
const [W, H] = SIZE;
const s = W / 1320;
const top = Math.round((kind === "ipad" ? 330 : 400) * (kind === "ipad" ? 1.15 : 1));
const FONT = "-apple-system, Helvetica Neue, Helvetica";
const big = await fitting(sharp, SHOTS.map((x) => x[1]), FONT, 600, kind === "ipad" ? 104 : 96, W * 0.9);
const small = await fitting(sharp, SHOTS.map((x) => x[2]), FONT, 400, kind === "ipad" ? 52 : 46, W * 0.9);
let k = 0;
for (const [name, title, line] of SHOTS) {
  const file = join(dir, `${name}.png`);
  if (!existsSync(file)) { console.log("missing", name); continue; }
  const dark = name === "15-nerves";
  const w = Math.round(W * (kind === "ipad" ? 0.84 : 0.86));
  const shot = await sharp(file).resize({ width: w }).toBuffer({ resolveWithObject: true });
  const h = Math.min(shot.info.height, H - top);
  const r = Math.round((kind === "ipad" ? 44 : 120) * (w / W) * (kind === "ipad" ? 1 : 1));
  const mask = Buffer.from(`<svg width="${w}" height="${h}"><path d="M0 ${r}A${r} ${r} 0 0 1 ${r} 0H${w - r}A${r} ${r} 0 0 1 ${w} ${r}V${h}H0Z" fill="#fff"/></svg>`);
  const screen = await sharp(shot.data).extract({ left: 0, top: 0, width: w, height: h }).composite([{ input: mask, blend: "dest-in" }]).png().toBuffer();
  const x = Math.round((W - w) / 2), b = Math.round(10 * s);
  const ink = dark ? "#FFFFFF" : "#14181F", quiet = dark ? "#B4BECD" : "#566072", ground = dark ? "#05070A" : "#FFFFFF", edge = dark ? "#2D3542" : "#D5DAE3";
  const base = `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}"><rect width="${W}" height="${H}" fill="${ground}"/>
    <text x="${W / 2}" y="${top * 0.46}" font-family="${FONT}" font-weight="600" font-size="${big}" letter-spacing="-2" fill="${ink}" text-anchor="middle">${esc(title)}</text>
    <text x="${W / 2}" y="${top * 0.72}" font-family="${FONT}" font-size="${small}" fill="${quiet}" text-anchor="middle">${esc(line)}</text>
    <path d="M${x - b} ${H}V${top + r}A${r + b} ${r + b} 0 0 1 ${x + r} ${top - b}H${x + w - r}A${r + b} ${r + b} 0 0 1 ${x + w + b} ${top + r}V${H}Z" fill="${edge}"/></svg>`;
  k += 1;
  await sharp(Buffer.from(base)).composite([{ input: screen, left: x, top }]).flatten({ background: ground }).removeAlpha().png().toFile(join(out, `${k}-${name}.png`));
}
console.log(kind, k, "pictures", SIZE.join("x"));
