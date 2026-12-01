// Magic War purchase verifier: a Cloudflare Worker.
//
// The game sends each store purchase here before granting it. The Worker asks
// Google or Apple directly whether the purchase is real, and answers
// { valid: true } or { valid: false, reason }.
//
//   POST /verify   { platform: "android" | "ios", productId, token, installId }
//     android: token = the Play purchase token
//     ios:     token = the StoreKit transaction id
//
// Gem packs (consumables) can only be redeemed by one install: the first
// install to verify a purchase owns it, and the same purchase from a different
// install is refused ("already-used"). Unlock Everything can be verified again
// by any install, which is how Restore Purchases works.
//
// Settings (wrangler.toml [vars]): PACKAGE_NAME, BUNDLE_ID, CONSUMABLES.
// Secrets (npx wrangler secret put NAME):
//   GOOGLE_SERVICE_ACCOUNT  the service account's JSON key file contents
//   APPLE_ISSUER_ID, APPLE_KEY_ID, APPLE_PRIVATE_KEY  (App Store Connect
//   "In-App Purchase" key; APPLE_PRIVATE_KEY is the .p8 file contents)
// KV namespace binding: REDEEMED (records which install redeemed a purchase).

const GOOGLE_SCOPE = "https://www.googleapis.com/auth/androidpublisher";
const GOOGLE_TOKEN_URL = "https://oauth2.googleapis.com/token";
const APPLE_PRODUCTION = "https://api.storekit.itunes.apple.com";
const APPLE_SANDBOX = "https://api.storekit-sandbox.itunes.apple.com";
const REDEEMED_TTL_SECONDS = 400 * 24 * 3600;
const MAX_BODY = 4096;

let googleToken = { value: "", expires: 0 }; // Cached between requests

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === "/health") return json({ ok: true });
    if (url.pathname !== "/verify") return json({ error: "not-found" }, 404);
    if (request.method !== "POST") return json({ error: "method-not-allowed" }, 405);

    let body;
    try {
      const text = await request.text();
      if (text.length > MAX_BODY) return json({ error: "too-large" }, 413);
      body = JSON.parse(text);
    } catch {
      return json({ error: "bad-json" }, 400);
    }
    const { platform, productId, token, installId } = body || {};
    if (!["android", "ios"].includes(platform) || !isId(productId) || !isToken(token) || !isId(installId)) {
      return json({ error: "bad-request" }, 400);
    }

    let result;
    try {
      result = platform === "android"
        ? await verifyGoogle(env, productId, token)
        : await verifyApple(env, productId, token);
    } catch (err) {
      // The store could not be asked (network, bad credentials): the game
      // keeps the purchase unfinished and tries again later.
      console.error("verify failed", platform, productId, String(err));
      return json({ valid: false, reason: "store-unavailable", retry: true }, 503);
    }
    if (!result.valid) return json(result);

    if (consumables(env).includes(productId)) {
      const owner = await redeem(env, `${platform}:${token}`, installId);
      if (owner !== installId) return json({ valid: false, reason: "already-used" });
    }
    return json({ valid: true });
  },
};

// --- Google Play -------------------------------------------------------------

async function verifyGoogle(env, productId, token) {
  const access = await googleAccessToken(env);
  const url = `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/` +
    `${encodeURIComponent(env.PACKAGE_NAME)}/purchases/products/${encodeURIComponent(productId)}` +
    `/tokens/${encodeURIComponent(token)}`;
  const res = await fetch(url, { headers: { Authorization: `Bearer ${access}` } });
  if (res.status === 404 || res.status === 410 || res.status === 400) {
    return { valid: false, reason: "not-found" };
  }
  if (!res.ok) throw new Error(`Google ${res.status}`);
  const purchase = await res.json();
  // purchaseState: 0 purchased, 1 cancelled (refunded), 2 pending.
  if (purchase.purchaseState === 2) return { valid: false, reason: "pending", retry: true };
  if (purchase.purchaseState !== 0) return { valid: false, reason: "cancelled" };
  return { valid: true };
}

async function googleAccessToken(env) {
  const now = Math.floor(Date.now() / 1000);
  if (googleToken.value && googleToken.expires - 60 > now) return googleToken.value;
  const account = JSON.parse(env.GOOGLE_SERVICE_ACCOUNT);
  const key = await crypto.subtle.importKey(
    "pkcs8", pemToDer(account.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const assertion = await signJwt(
    { alg: "RS256", typ: "JWT" },
    { iss: account.client_email, scope: GOOGLE_SCOPE, aud: GOOGLE_TOKEN_URL, iat: now, exp: now + 3600 },
    key, { name: "RSASSA-PKCS1-v1_5" });
  const res = await fetch(GOOGLE_TOKEN_URL, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: `grant_type=${encodeURIComponent("urn:ietf:params:oauth:grant-type:jwt-bearer")}&assertion=${assertion}`,
  });
  if (!res.ok) throw new Error(`Google token ${res.status}`);
  const data = await res.json();
  googleToken = { value: data.access_token, expires: now + (data.expires_in || 3600) };
  return googleToken.value;
}

// --- Apple App Store -----------------------------------------------------------

async function verifyApple(env, productId, transactionId) {
  const auth = await appleJwt(env);
  // TestFlight and Xcode purchases live in the sandbox: try production first.
  for (const base of [APPLE_PRODUCTION, APPLE_SANDBOX]) {
    const res = await fetch(`${base}/inApps/v1/transactions/${encodeURIComponent(transactionId)}`, {
      headers: { Authorization: `Bearer ${auth}` },
    });
    if (res.status === 404) continue;
    if (!res.ok) throw new Error(`Apple ${res.status}`);
    const { signedTransactionInfo } = await res.json();
    // Fetched straight from Apple over HTTPS, so the payload is trusted as is.
    const tx = jwsPayload(signedTransactionInfo);
    if (tx.bundleId !== env.BUNDLE_ID) return { valid: false, reason: "wrong-app" };
    if (tx.productId !== productId) return { valid: false, reason: "wrong-product" };
    if (String(tx.transactionId) !== String(transactionId)) return { valid: false, reason: "wrong-transaction" };
    if (tx.revocationDate) return { valid: false, reason: "cancelled" };
    return { valid: true };
  }
  return { valid: false, reason: "not-found" };
}

async function appleJwt(env) {
  const now = Math.floor(Date.now() / 1000);
  const key = await crypto.subtle.importKey(
    "pkcs8", pemToDer(env.APPLE_PRIVATE_KEY),
    { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  return signJwt(
    { alg: "ES256", kid: env.APPLE_KEY_ID, typ: "JWT" },
    { iss: env.APPLE_ISSUER_ID, iat: now, exp: now + 1200, aud: "appstoreconnect-v1", bid: env.BUNDLE_ID },
    key, { name: "ECDSA", hash: "SHA-256" });
}

// --- Redemption records ----------------------------------------------------------

async function redeem(env, key, installId) {
  // First install to verify a consumable purchase owns it; later calls from
  // the same install (e.g. after a crash before granting) still pass.
  const owner = await env.REDEEMED.get(key);
  if (owner) return owner;
  await env.REDEEMED.put(key, installId, { expirationTtl: REDEEMED_TTL_SECONDS });
  return installId;
}

function consumables(env) {
  return String(env.CONSUMABLES || "").split(",").map((s) => s.trim()).filter(Boolean);
}

// --- Helpers ---------------------------------------------------------------------

async function signJwt(header, payload, key, algorithm) {
  const input = `${b64url(JSON.stringify(header))}.${b64url(JSON.stringify(payload))}`;
  const signature = await crypto.subtle.sign(algorithm, key, new TextEncoder().encode(input));
  return `${input}.${b64url(new Uint8Array(signature))}`;
}

function jwsPayload(jws) {
  const part = String(jws).split(".")[1];
  const padded = part.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((part.length + 3) % 4);
  return JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(padded), (c) => c.charCodeAt(0))));
}

function b64url(data) {
  const bytes = typeof data === "string" ? new TextEncoder().encode(data) : data;
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function pemToDer(pem) {
  const base64 = String(pem).replace(/-----[^-]+-----/g, "").replace(/\\n/g, "").replace(/\s+/g, "");
  return Uint8Array.from(atob(base64), (c) => c.charCodeAt(0)).buffer;
}

function isId(value) {
  return typeof value === "string" && /^[A-Za-z0-9._-]{1,100}$/.test(value);
}

function isToken(value) {
  return typeof value === "string" && /^[A-Za-z0-9._:-]{1,1000}$/.test(value);
}

function json(data, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
}
