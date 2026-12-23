/** Lets the export tools import the site's own TypeScript modules as they are ("@/", "@shared/", no extensions). */
import { registerHooks } from "node:module";
import { existsSync, readFileSync, statSync } from "node:fs";
import { dirname, join, resolve as path } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

export const APP = path(dirname(fileURLToPath(import.meta.url)), "../../apps/app");
const ROOTS = { "@/": join(APP, "src"), "@shared/": path(APP, "../shared") };

function file(base) {
  for (const p of [base, `${base}.ts`, `${base}.tsx`, `${base}.json`, join(base, "index.ts")]) {
    if (existsSync(p) && statSync(p).isFile()) return p;
  }
  return null;
}

registerHooks({
  resolve(id, context, next) {
    if (id === "server-only") return { url: "data:text/javascript,", shortCircuit: true };
    const root = Object.keys(ROOTS).find((r) => id.startsWith(r));
    const from = context.parentURL?.startsWith("file:") ? dirname(fileURLToPath(context.parentURL)) : null;
    const base = root ? join(ROOTS[root], id.slice(root.length)) : id.startsWith(".") && from ? path(from, id) : null;
    const hit = base && file(base);
    if (hit) {
      return hit.endsWith(".json")
        ? { url: pathToFileURL(hit).href, shortCircuit: true, importAttributes: { type: "json" } }
        : { url: pathToFileURL(hit).href, shortCircuit: true };
    }
    return next(id, context);
  },
  // The describe level's near misses are private to the quiz module. The export reads them through this one added line,
  // so the app's wrong answers are the site's own and the module itself stays as it is.
  load(url, context, next) {
    if (url.endsWith("/src/lib/atlas/quiz.ts")) {
      const source = readFileSync(fileURLToPath(url), "utf8");
      return { format: "module-typescript", shortCircuit: true, source: `${source}\nexport const __app = { nearMisses, everydayName, firstSentence, bySystem, askable };\n` };
    }
    return next(url, context);
  },
});

export const site = (p) => import(pathToFileURL(join(APP, p)).href);
