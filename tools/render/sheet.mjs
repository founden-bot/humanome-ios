// Lays pictures side by side on one sheet: node sheet.mjs <folder> <out.jpg> [columns] [width]
import { createRequire } from "node:module";
import { readdirSync } from "node:fs";
import { join } from "node:path";
import { APP } from "../site-modules.mjs";
const sharp = createRequire(join(APP, "package.json"))("sharp");
const [dir, out, cols = "4", width = "400"] = process.argv.slice(2);
const files = readdirSync(dir).filter((f) => /\.png$/.test(f)).sort();
const w = Number(width), n = Number(cols);
const tiles = await Promise.all(files.map((f) => sharp(join(dir, f)).resize({ width: w }).toBuffer({ resolveWithObject: true })));
const h = Math.max(...tiles.map((t) => t.info.height));
await sharp({ create: { width: n * (w + 6), height: Math.ceil(files.length / n) * (h + 6), channels: 3, background: "#777" } })
  .composite(tiles.map((t, i) => ({ input: t.data, left: (i % n) * (w + 6), top: Math.floor(i / n) * (h + 6) })))
  .jpeg({ quality: 86 }).toFile(out);
