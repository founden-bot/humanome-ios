// The app icon from the site's own mark (apps/app/public/brand/icon.svg): the crimson hexagon, centred, on the same
// crimson at 10% over white (over near-black for the dark home screen). Square and opaque; iOS rounds the corners.
import { createRequire } from "node:module";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { APP } from "./site-modules.mjs";
const sharp = createRequire(join(APP, "package.json"))("sharp");
const mark = readFileSync(join(APP, "public/brand/icon.svg"), "utf8").match(/<polygon[^>]+>/)[0];
const out = join(dirname(fileURLToPath(import.meta.url)), "../HumanomeApp/Support/Assets.xcassets/AppIcon.appiconset");
for (const [name, ground] of [["icon", "#FFFFFF"], ["icon-dark", "#14181F"]]) {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 128 128"><rect width="128" height="128" fill="${ground}"/><rect width="128" height="128" fill="#E23B4E" fill-opacity="${name === "icon" ? 0.1 : 0.14}"/>${mark}</svg>`;
  await sharp(Buffer.from(svg)).resize(1024, 1024).flatten({ background: ground }).removeAlpha().png().toFile(join(out, `${name}.png`));
}
