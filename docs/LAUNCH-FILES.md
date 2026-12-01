# Magic War: where the launch files are

Everything for the store launch lives in the Magic War folder
(`D:\Godot\Magic War`). Copies in Downloads or Google Drive are only copies;
these are the originals.

Business details are still placeholders (`[BUSINESS NAME]`, `[CONTACT EMAIL]`,
`[BUSINESS ADDRESS]`, `[WEBSITE]`, `[EFFECTIVE DATE]`, `[GOVERNING LAW]`): search
for them and fill them in once the business exists.

## In the project (`D:\Godot\Magic War\magic-war`)

| What | Where |
|---|---|
| Privacy policy (text, PDF, Word) | `docs/legal/privacy-policy.md`, `docs/legal/Magic War - Privacy Policy.pdf` / `.docx` |
| Terms of service (text, PDF, Word) | `docs/legal/terms-of-service.md`, `docs/legal/Magic War - Terms of Service.pdf` / `.docx` |
| Store listing text (name, descriptions, keywords) | `store-listing/store-listing-text.md` and `.pdf` |
| Answers for the store forms (Data safety, App Privacy, ratings, products) | `store-listing/store-form-answers.md` and `.pdf` |
| App icons (Apple 1024, Google 512) | `store-listing/icons/` |
| Google Play feature graphic | `store-listing/feature-graphic/` |
| Screenshots (iPhone, iPad, Google Play) | `store-listing/screenshots/` |
| Android ads and purchases: setup and testing | `docs/android-ads-and-purchases.md` |
| iOS builds (TestFlight) | `docs/ios-testflight-setup.md`, `.github/workflows/ios-testflight.yml` |
| Purchase checking server (Cloudflare Worker) | `server/purchase-verifier/` (setup in its `README.md`) |
| Play Store build script (signed `.aab`) | `tools/build-android-release.ps1` |
| Web publish script | `tools/publish.ps1` |
| Tools that made the screenshots, icon and PDFs | `tools/store-art/` |
| Ads code / purchases code | `autoload/ads.gd`, `autoload/store.gd` |
| Ad and purchase plugins | `addons/AdmobPlugin`, `addons/GodotGooglePlayBilling`, `addons/godot-iap` |

Godot is told to skip `docs/`, `store-listing/`, `server/` and
`tools/store-art/` (each has a `.gdignore`), so none of it ends up inside the
game.

## Next to the project, never in git

| What | Where |
|---|---|
| Android upload key and its password notes | `D:\Godot\Magic War\signing-keys\` |

Back up the key and its password (steps in the README there). It is kept out of
the project folder on purpose, so it can never be committed or published.

## On this PC only (rebuildable)

| What | Where |
|---|---|
| Android build tools (Java 17, Android SDK, NDK) | `D:\Godot\android-tools\` |
| Built Android test app / Play bundle | `build/android/` (not in git) |

## Art licences

Status of the Tiny Swords and Items Pack licences: `docs/art-licences.md`.

