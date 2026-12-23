/**
 * Everything the app says about the body, from the site's own modules, as one JSON file (HumanomeApp/Data/Atlas.swift
 * reads it). Nothing here is typed by hand: a part, a quiz, a clue or a limit that changes on the site changes in the
 * app with the next build.
 *
 * Run: node ios/tools/export-data.mjs <out file>
 */
import { mkdirSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { APP, site } from "./site-modules.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const out = resolve(process.argv[2] ?? join(here, "../Generated/Data/atlas.json"));
mkdirSync(dirname(out), { recursive: true });

const D = await site("src/lib/atlas/descriptions.ts");
const Q = await site("src/lib/atlas/quiz.ts");
const T = await site("src/lib/atlas/anatomy-tree.ts");
const I = await site("src/lib/atlas/anatomy-index.ts");
const Z = await site("src/lib/atlas/z-systems.ts");
const A = await site("src/lib/atlas/atlas-data.ts");
const X = await site("src/lib/atlas/ask-context.ts");
const M = await site("src/lib/atlas/quiz-marking.ts");
const L = await site("src/lib/explorer-limit.ts");
const C = await site("src/lib/credits.ts");
const P = await site("src/lib/pro.ts");

const some = (o) => Object.fromEntries(Object.entries(o).filter(([, v]) => v !== null && v !== undefined && !(Array.isArray(v) && !v.length)));
const parts = D.getParts();
const at = new Map(parts.map((p, i) => [p.k, i]));
const idx = (keys) => (keys ?? []).map((k) => at.get(k)).filter((i) => i !== undefined);

const outParts = parts.map((p) => {
  const d = D.getDescription(p.k);
  const c = T.anatomyConnections(p.k);
  const twin = D.bilateralCounterpart(p.k);
  return some({
    k: p.k,
    l: p.l,
    s: p.s,
    c: D.partCommonName(p.l),
    t: d?.t ?? D.describePart(p.l, p.s),
    u: d?.u,
    w: p.whole,
    o: twin ? at.get(twin.k) : undefined,
    g: c?.groups?.slice(0, 5),
    pl: c?.parent ? c.parentLabel : undefined,
    pi: c?.parent ? at.get(c.parent.key) : undefined,
    cl: c?.children?.length ? c.childrenLabel : undefined,
    ci: c ? idx(c.children.map((x) => x.key)) : undefined,
    h: I.canonicalAnatomyHrefForKey(p.k),
    n: D.partSearchNames(p).filter((n) => n !== p.l).slice(0, 6),
  });
});

// Quiz structures, once each, and the sets as lists of them.
const structures = [];
const sAt = new Map();
const add = (s) => {
  const key = `${s.id}|${s.marking ? s.marking.set : ""}`;
  if (sAt.has(key)) return sAt.get(key);
  const q = Q.quizTeaching(s);
  const clue = Q.quizDescribeClue(s);
  const m = s.marking;
  const i = structures.length;
  sAt.set(key, i);
  structures.push(
    some({
      id: s.id,
      n: s.name,
      s: s.system,
      left: s.composite ? undefined : idx(s.keys.left),
      right: s.composite ? undefined : idx(s.keys.right),
      mid: idx(s.composite ? Object.values(s.keys).flatMap((k) => k ?? []) : s.keys.mid),
      r: at.get(s.repKey),
      e: Q.__app.everydayName(s),
      f: q ? Q.__app.firstSentence(q.text) ?? undefined : undefined,
      u: q?.wikipediaUrl,
      clue: clue?.map((seg) => some({ t: seg.text, a: seg.answer })),
      pin: m
        ? {
            part: at.get(m.part),
            context: idx(m.context),
            at: m.at,
            also: m.also,
            dir: M.MARKING_VIEW_DIR[m.view],
            reach: m.reach,
            rivals: m.rivals,
          }
        : undefined,
    }),
  );
  return i;
};

// A seeded random, so two exports of the same site are the same file.
let seed = 20261222;
const random = () => {
  seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0;
  return seed / 4294967296;
};
const near = (s, pool, wider) => {
  const clue = Q.quizDescribeClue(s);
  if (!clue) return [];
  const names = new Set();
  for (let r = 0; r < 3; r++) for (const n of Q.__app.nearMisses(s, clue, pool, random)) names.add(n);
  if (names.size < 3 && wider) for (const n of Q.__app.nearMisses(s, clue, wider, random, [...names])) names.add(n);
  return [...names];
};
const systemPools = Q.__app.bySystem();
const systemNear = new Map();
const nearInSystem = (s) => {
  if (!systemNear.has(s.id)) systemNear.set(s.id, near(s, systemPools.get(s.system) ?? [], null));
  return systemNear.get(s.id);
};

const sets = Q.QUIZ_SETS.map((def) => {
  const list = Q.quizSetStructures(def.id);
  const exam = "exam" in def.source;
  const describe = Q.quizLevelAvailable(def.id, "describe");
  const region = Q.quizSetRegion(def.id);
  return some({
    id: def.id,
    title: def.title,
    blurb: def.blurb,
    section: def.section,
    tier: def.tier,
    exam: exam || undefined,
    items: list.map(add),
    region: region ? idx(Object.values(region).flat()) : undefined,
    // Per item: the names a describe question may offer beside it.
    near: describe ? list.map((s) => (exam ? nearInSystem(s) : near(s, list, systemPools.get(s.system)))) : undefined,
    next: Q.quizNextSets(def.id, 2).map((n) => n.id),
  });
});

const affects = Object.fromEntries(
  Z.AFFECT_IDS.map((id) => {
    const h = Z.conditionHighlight([id]);
    return [
      id,
      {
        label: X.AFFECT_LABELS[id] ?? id,
        local: Z.affectIsLocalizable(id),
        parts: parts.flatMap((p, i) => (h.match(p.s, p.k.toLowerCase()) ? [i] : [])),
      },
    ];
  }),
);

// The external genitals and what runs through them. The apps draw them only when someone asks for them (Atlas.leftOut in
// both apps): the opening view is for a classroom, and the stores' age ratings rest on it (IARC "rarely", 22 Dec 2026).
const onAsk = [
  "Corpus cavernosum of penis", "Corpus spongiosum of penis", "Glans penis", "Testis.l", "Testis.r", "Epididymis.l", "Epididymis.r",
  "Urethra", "Ductus deferens.l", "Ductus deferens.r",
  "Deep artery of penis.l", "Deep artery of penis.r", "Dorsal artery of penis.l", "Dorsal artery of penis.r", "Deep dorsal vein of penis", "Superficial dorsal veins of penis",
  "Urogenital region.l", "Urogenital region.r",
].map((k) => {
  if (!at.has(k)) throw new Error(`no part ${k}`);
  return at.get(k);
});
const unlisted = parts.filter((p, i) => /penis|penile|testis|testic|scrot|epididym/i.test(p.k) && !onAsk.includes(i));
if (unlisted.length) console.log("still drawn at the start, judge each:", unlisted.map((p) => p.k).join(", "));

const conditions = A.FEATURED_CONDITIONS.map((c) =>
  some({ id: c.id, n: c.commonName ?? c.name, m: c.commonName ? c.name : undefined, c: c.category, t: c.summary, a: c.affects, g: c.signals }),
);

const data = {
  version: 1,
  systems: Z.SYSTEM_LAYERS.map((s) => ({ id: s.id, label: s.label, blurb: s.blurb, swatch: s.swatch, on: s.defaultOn })),
  parts: outParts,
  onAsk,
  structures,
  sections: Q.QUIZ_SECTIONS,
  levels: Q.QUIZ_LEVELS,
  sets,
  affects,
  conditions,
  rules: {
    round: Q.QUIZ_ROUND,
    exam: Q.EXAM_ROUND,
    sample: Q.QUIZ_SAMPLE_SIZE,
    freeParts: L.EXPLORER_LIMIT.selections - 1,
    freePartsNotice: L.EXPLORER_LIMIT.softSelections,
    windowDays: L.EXPLORER_LIMIT.windowDays,
    freeQuestions: C.ANON_FREE_LIMIT,
    proQuestionsPerDay: P.PRO_TUTOR_DAILY_CAP,
    quizStructures: Q.quizStructureCount(),
  },
};
writeFileSync(out, JSON.stringify(data));
// What the site's page about the app says of it (src/lib/app-store-listing.ts), counted here so it is never typed there.
writeFileSync(join(APP, "src/data/ios-app.json"), JSON.stringify({ parts: outParts.length, quizzes: sets.length, freeQuizzes: sets.filter((s) => s.tier === "free").length, sample: data.rules.sample, structures: data.rules.quizStructures, conditions: conditions.length, freeParts: data.rules.freeParts, windowDays: data.rules.windowDays, freeQuestions: data.rules.freeQuestions, proQuestionsPerDay: data.rules.proQuestionsPerDay }) + "\n");
console.log("parts", outParts.length, "| structures", structures.length, "| sets", sets.length, "free", sets.filter((s) => s.tier === "free").length, "| describe sets", sets.filter((s) => s.near).length, "| affects", Object.keys(affects).length, "| conditions", conditions.length, "| MB", (Buffer.byteLength(JSON.stringify(data)) / 1e6).toFixed(2));
console.log(JSON.stringify(data.rules));
const thin = sets.filter((s) => s.near).flatMap((s) => s.near.filter((n, i) => n.length && n.length < 3).map(() => s.id));
console.log("describe items with fewer than 3 fair wrong answers", thin.length);
