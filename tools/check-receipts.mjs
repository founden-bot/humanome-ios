// Runs the site's own App Store receipt check (apps/app/src/lib/app-store.ts) against a certificate chain made for the
// test: a real purchase opens Pro, and each way of faking one is refused. Usage: node check-receipts.mjs <folder of test certificates>
import { readFileSync } from "node:fs";
import { X509Certificate, createPrivateKey, sign } from "node:crypto";
import { join } from "node:path";
import { site } from "./site-modules.mjs";
const { checkAppStoreTransaction } = await site("src/lib/app-store.ts");
const dir = process.argv[2];
const pem = (n) => new X509Certificate(readFileSync(join(dir, `${n}.pem`)));
const key = (n) => createPrivateKey(readFileSync(join(dir, `${n}.key`)));
const b64 = (o) => Buffer.from(typeof o === "string" ? o : JSON.stringify(o)).toString("base64url");
const root = pem("root");
const good = { bundleId: "co.humanome.app", productId: "co.humanome.app.pro.yearly", originalTransactionId: "2000000123456789", signedDate: Date.now(), expiresDate: Date.now() + 86_400_000, environment: "Sandbox" };
function jws(payload, { chain = ["leaf", "int", "root"], by = "leaf", alg = "ES256" } = {}) {
  const head = b64({ alg, x5c: chain.map((c) => pem(c).raw.toString("base64")) });
  const data = `${head}.${b64(payload)}`;
  return `${data}.${sign("sha256", Buffer.from(data), { key: key(by), dsaEncoding: "ieee-p1363" }).toString("base64url")}`;
}
const check = (t, fp = root.fingerprint256) => { const r = checkAppStoreTransaction(t, Date.now(), fp); return r.ok ? `ok:${r.purchase.plan}:${r.purchase.sandbox}` : r.reason; };
const real = jws(good);
const [h, , s] = real.split(".");
const cases = [
  ["a real purchase", check(real), "ok:yearly:true"],
  ["the same, against Apple's real root", checkAppStoreTransaction(real).reason, "untrusted"],
  ["its end moved later after signing", check(`${h}.${b64({ ...good, expiresDate: good.expiresDate + 9e10 })}.${s}`), "untrusted"],
  ["signed with another key", check(jws(good, { by: "bad" })), "untrusted"],
  ["a leaf without Apple's marker", check(jws(good, { chain: ["plain", "int", "root"] })), "untrusted"],
  ["the intermediate left out", check(jws(good, { chain: ["leaf", "root", "root"] })), "untrusted"],
  ["no signature algorithm", check(jws(good, { alg: "none" })), "untrusted"],
  ["another app", check(jws({ ...good, bundleId: "com.example" })), "other_app"],
  ["an unknown product", check(jws({ ...good, productId: "co.humanome.app.other" })), "other_app"],
  ["ended", check(jws({ ...good, expiresDate: Date.now() - 1000 })), "ended"],
  ["refunded", check(jws({ ...good, revocationDate: Date.now() })), "ended"],
  ["signed before the certificates existed", check(jws({ ...good, signedDate: 1 })), "untrusted"],
  ["nothing", check(undefined), "unreadable"],
  ["noise", check("a.b.c"), "unreadable"],
];
let bad = 0;
for (const [name, got, want] of cases) { const ok = got === want; if (!ok) bad++; console.log(ok ? "pass" : "FAIL", name, ok ? "" : `got ${got}, want ${want}`); }
process.exit(bad ? 1 : 0);
