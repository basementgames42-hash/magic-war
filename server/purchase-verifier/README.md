# Magic War purchase checker

A small Cloudflare Worker that confirms every in-app purchase with Google or
Apple before the game grants it. It stops fake-purchase tools, refunds that
were reversed before the game saw them, and one gem purchase being shared
across many devices. Free on Cloudflare's plan at this game's size.

**How it fits:** the game (`autoload/store.gd`) still checks each purchase on
the phone. With `VERIFY_URL` set, it also asks this server, and only grants
when the server says `valid`. If the server can't be reached, nothing is lost:
the purchase stays unfinished in the store and is retried later.

## What it needs (after the business and store accounts exist)

1. **Cloudflare account** (free): https://dash.cloudflare.com/sign-up
2. **Google service account** that can read purchases:
   - Google Cloud console: create a project, enable the
     "Google Play Android Developer API", create a service account, and make a
     JSON key for it.
   - Play Console > Users and permissions: invite the service account's email
     with the "View financial data, orders and cancellation survey responses"
     permission for the Magic War app.
3. **Apple In-App Purchase key**: App Store Connect > Users and Access >
   Integrations > In-App Purchase: generate a key. Note the Key ID and the
   Issuer ID, and download the `.p8` file (it can only be downloaded once).

Keep the JSON and `.p8` files private; never commit them.

## One-time setup (in a terminal, in this folder)

```powershell
npx wrangler login
npx wrangler kv namespace create REDEEMED
```

Paste the KV id it prints into `wrangler.toml`, then add the secrets (each
command asks for the value; paste the whole file contents for the two keys):

```powershell
npx wrangler secret put GOOGLE_SERVICE_ACCOUNT
npx wrangler secret put APPLE_ISSUER_ID
npx wrangler secret put APPLE_KEY_ID
npx wrangler secret put APPLE_PRIVATE_KEY
npx wrangler deploy
```

`deploy` prints the address, e.g.
`https://magic-war-purchases.<your-subdomain>.workers.dev`. Put
`<that address>/verify` in `VERIFY_URL` in `autoload/store.gd` and rebuild the
game. Check it is up at `<that address>/health`.

## Test it locally (no accounts needed)

```powershell
node server/purchase-verifier/test/verify.test.mjs
```

Runs 21 checks against fake Google and Apple servers with throwaway keys:
valid, refunded, pending and made-up purchases, the one-install rule for gem
packs, Restore Purchases for Unlock Everything, TestFlight (sandbox)
purchases, bad requests and store outages.

## What it stores

Only, for gem-pack purchases: the store's purchase token / transaction id and
the game's random install id (no personal data), kept for 400 days in
Cloudflare KV so the same purchase can't be redeemed by a second install.

## Not covered

- **Refunds after the purchase was granted** are not taken back in the game.
  That would need Google's Voided Purchases API and Apple's server
  notifications, plus a way to reach the player's save.
- The game's save is on the device, so a determined player can still edit
  their own gem count; this server protects the payment, not the save.
