// Local test for the purchase verifier (no network, no Cloudflare account):
//   node server/purchase-verifier/test/verify.test.mjs
// Generates throwaway RSA / EC keys, fakes Google's and Apple's servers, and
// checks the Worker's signed JWTs and its decisions.
import worker from "../src/index.js";

const results = [];
const check = (ok, name) => { results.push(ok); console.log(`${ok ? "PASS" : "FAIL"} ${name}`); };
const b64url = (buf) => Buffer.from(buf).toString("base64url");
const pem = (der, label) => `-----BEGIN ${label}-----\n${Buffer.from(der).toString("base64").match(/.{1,64}/g).join("\n")}\n-----END ${label}-----\n`;

// Throwaway keys standing in for the Google service account and Apple .p8 key.
const rsa = await crypto.subtle.generateKey(
  { name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" }, true, ["sign", "verify"]);
const ec = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);

const kv = new Map();
const env = {
  PACKAGE_NAME: "com.basementgames.magicwar",
  BUNDLE_ID: "com.basementgames.magicwar",
  CONSUMABLES: "gems_100,gems_550,gems_1200",
  GOOGLE_SERVICE_ACCOUNT: JSON.stringify({
    client_email: "verifier@test.iam.gserviceaccount.com",
    private_key: pem(await crypto.subtle.exportKey("pkcs8", rsa.privateKey), "PRIVATE KEY"),
  }),
  APPLE_ISSUER_ID: "issuer-123", APPLE_KEY_ID: "KEY123",
  APPLE_PRIVATE_KEY: pem(await crypto.subtle.exportKey("pkcs8", ec.privateKey), "PRIVATE KEY"),
  REDEEMED: { get: async (k) => kv.get(k) ?? null, put: async (k, v) => { kv.set(k, v); } },
};

async function jwtValid(jwt, key, algorithm) {
  const [h, p, s] = jwt.split(".");
  return crypto.subtle.verify(algorithm, key, Buffer.from(s, "base64url"), new TextEncoder().encode(`${h}.${p}`));
}
const claims = (jwt) => JSON.parse(Buffer.from(jwt.split(".")[1], "base64url"));

// Fake stores.
const google = { "tok-ok": 0, "tok-refunded": 1, "tok-pending": 2 };
const apple = {
  "1001": { productId: "unlock_all", sandbox: false },
  "1002": { productId: "gems_100", sandbox: true },
  "1003": { productId: "gems_550", sandbox: false, revocationDate: 1730000000000 },
  "1004": { productId: "gems_100", sandbox: false, bundleId: "com.someone.else" },
};
let seen = { googleAssertion: null, googleBearer: null, appleJwt: null };
globalThis.fetch = async (url, init = {}) => {
  url = String(url);
  if (url === "https://oauth2.googleapis.com/token") {
    seen.googleAssertion = new URLSearchParams(init.body).get("assertion");
    return Response.json({ access_token: "google-access", expires_in: 3600 });
  }
  if (url.startsWith("https://androidpublisher.googleapis.com/")) {
    seen.googleBearer = init.headers.Authorization;
    const token = decodeURIComponent(url.split("/tokens/")[1]);
    if (!(token in google)) return new Response("{}", { status: 404 });
    return Response.json({ purchaseState: google[token], consumptionState: 0 });
  }
  const m = url.match(/^(https:\/\/api\.storekit(-sandbox)?\.itunes\.apple\.com)\/inApps\/v1\/transactions\/(\d+)$/);
  if (m) {
    seen.appleJwt = init.headers.Authorization.replace("Bearer ", "");
    const tx = apple[m[3]];
    const isSandbox = Boolean(m[2]);
    if (!tx || tx.sandbox !== isSandbox) return new Response("{}", { status: 404 });
    const payload = { transactionId: m[3], productId: tx.productId, bundleId: tx.bundleId || env.BUNDLE_ID, revocationDate: tx.revocationDate };
    return Response.json({ signedTransactionInfo: `${b64url('{"alg":"ES256"}')}.${b64url(JSON.stringify(payload))}.sig` });
  }
  throw new Error("unexpected fetch " + url);
};

const verify = async (body) => {
  const res = await worker.fetch(new Request("https://w/verify", { method: "POST", body: JSON.stringify(body) }), env);
  return { status: res.status, ...(await res.json()) };
};

// Google Play
let r = await verify({ platform: "android", productId: "gems_100", token: "tok-ok", installId: "A" });
check(r.valid === true, "android: paid gem pack is valid");
check(await jwtValid(seen.googleAssertion, rsa.publicKey, { name: "RSASSA-PKCS1-v1_5" }), "android: Google sign-in JWT signature verifies");
const gc = claims(seen.googleAssertion);
check(gc.scope.includes("androidpublisher") && gc.aud === "https://oauth2.googleapis.com/token", "android: JWT has the right scope and audience");
check(seen.googleBearer === "Bearer google-access", "android: Play API called with the access token");
r = await verify({ platform: "android", productId: "gems_100", token: "tok-ok", installId: "A" });
check(r.valid === true, "android: same install may verify again (crash before granting)");
r = await verify({ platform: "android", productId: "gems_100", token: "tok-ok", installId: "B" });
check(r.valid === false && r.reason === "already-used", "android: another install can't reuse a gem purchase");
r = await verify({ platform: "android", productId: "gems_550", token: "tok-refunded", installId: "A" });
check(r.valid === false && r.reason === "cancelled", "android: refunded purchase refused");
r = await verify({ platform: "android", productId: "gems_550", token: "tok-pending", installId: "A" });
check(r.valid === false && r.reason === "pending", "android: pending purchase not granted yet");
r = await verify({ platform: "android", productId: "gems_100", token: "tok-made-up", installId: "A" });
check(r.valid === false && r.reason === "not-found", "android: made-up token refused");

// Apple
r = await verify({ platform: "ios", productId: "unlock_all", token: "1001", installId: "A" });
check(r.valid === true, "ios: production purchase valid");
check(await jwtValid(seen.appleJwt, ec.publicKey, { name: "ECDSA", hash: "SHA-256" }), "ios: App Store Server API JWT signature verifies");
const ac = claims(seen.appleJwt);
check(ac.aud === "appstoreconnect-v1" && ac.bid === env.BUNDLE_ID && ac.iss === "issuer-123", "ios: JWT has issuer, audience and bundle id");
r = await verify({ platform: "ios", productId: "unlock_all", token: "1001", installId: "B" });
check(r.valid === true, "ios: Unlock Everything restores on another install");
r = await verify({ platform: "ios", productId: "gems_100", token: "1002", installId: "A" });
check(r.valid === true, "ios: sandbox (TestFlight) purchase valid");
r = await verify({ platform: "ios", productId: "gems_550", token: "1003", installId: "A" });
check(r.valid === false && r.reason === "cancelled", "ios: refunded (revoked) purchase refused");
r = await verify({ platform: "ios", productId: "gems_100", token: "1004", installId: "A" });
check(r.valid === false && r.reason === "wrong-app", "ios: purchase from another app refused");
r = await verify({ platform: "ios", productId: "gems_1200", token: "1001", installId: "A" });
check(r.valid === false && r.reason === "wrong-product", "ios: transaction for a different product refused");
r = await verify({ platform: "ios", productId: "gems_100", token: "9999", installId: "A" });
check(r.valid === false && r.reason === "not-found", "ios: unknown transaction refused");

// Bad input and store outages
r = await verify({ platform: "web", productId: "gems_100", token: "x", installId: "A" });
check(r.status === 400, "bad platform rejected");
r = await worker.fetch(new Request("https://w/verify", { method: "GET" }), env);
check(r.status === 405, "GET rejected");
const realFetch = globalThis.fetch;
globalThis.fetch = async () => new Response("boom", { status: 500 });
r = await verify({ platform: "ios", productId: "gems_100", token: "1002", installId: "A" });
check(r.status === 503 && r.retry === true, "store outage -> retry later, nothing granted");
globalThis.fetch = realFetch;

const failed = results.filter((ok) => !ok).length;
console.log(failed ? `${failed} FAILED` : `All ${results.length} checks passed`);
process.exit(failed ? 1 : 0);
