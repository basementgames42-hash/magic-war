# Magic War: answers for the store forms

Prepared answers for the questionnaires Google Play Console and App Store
Connect ask before release. They describe the game as built: no accounts, the
save stays on the device, optional rewarded ads from Google AdMob, in-app
purchases through Google Play / Apple, and (planned, item 7) a small server
that checks purchases are genuine.

**Check before submitting:** the stores reword these forms from time to time,
and Google publishes its own list of what the AdMob SDK collects. Compare with
Google's current "AdMob data disclosure" page and update if it differs. If the
purchase-checking server is not built, remove "Purchase history" below.

---

# Google Play Console

## App content > Privacy policy
URL: [WEBSITE]/privacy

## App content > App access
**All functionality is available without special access.** No login, no account.

## App content > Ads
**Yes, my app contains ads.** (Optional rewarded ads from Google AdMob.)

## App content > Content rating (IARC questionnaire)

- **Category:** Game
- **Violence:** Yes. Fantasy/cartoon violence: the hero fights monsters and
  fantasy creatures with swords and spells. No blood, gore or dismemberment,
  no violence against realistic humans, not realistic.
- **Fear / horror:** No (cartoon skeletons and monsters, not frightening imagery).
- **Sexuality / nudity:** No.
- **Language (profanity, crude humour):** No.
- **Controlled substances (drugs, alcohol, tobacco):** No.
- **Gambling or simulated gambling:** No.
- **Random paid items (loot boxes):** No. Everything bought has a fixed, known content.
- **Users can interact or exchange content (chat, user content):** No.
- **Shares the user's current location with other users:** No.
- **Digital purchases:** Yes (in-app purchases).
- **Unrestricted internet access (web browser):** No.
- **Ads:** Yes.

Expected result: about **Everyone 10+ (ESRB)** / **PEGI 7**, with
"Fantasy Violence", "In-App Purchases" notices.

## App content > Target audience and content
- **Target age groups:** 13-15, 16-17, 18 and over. (Not under 13: keeps the
  game out of the Families programme, which has stricter ad rules.)
- **Could the app unintentionally appeal to children?** Answer honestly. The
  pixel-art style may appeal to children; if asked, explain that the game is
  designed for teens and adults, shows ads rated for general audiences
  (the AdMob plugin's maximum ad content rating is G, its default) and collects no personal
  information directly.

## App content > Advertising ID
- **Does your app use an advertising ID?** Yes.
- **Purpose:** Advertising or marketing; Analytics; Fraud prevention, security
  and compliance. (Used by the Google Mobile Ads SDK.)

## App content > Government apps / Financial features / Health / News
- Not a government app. No financial features. No health features. Not a news app.

## App content > Data safety

**Does your app collect or share any of the required user data types?** Yes.
**Is all of the user data collected by your app encrypted in transit?** Yes.
**Do you provide a way for users to request that their data is deleted?** No
(the game has no accounts and keeps no personal data on our side; ad data is
held by Google, and players can reset or delete their advertising ID in their
device settings). If the form requires a deletion method, give the contact
email in the privacy policy.

Data types (collected = leaves the device; shared = goes to a third party):

| Data type | Collected | Shared | Optional? | Purposes |
|---|---|---|---|---|
| **Location > Approximate location** (from IP address, by AdMob) | Yes | Yes (Google AdMob) | No | Advertising or marketing; Analytics; Fraud prevention, security and compliance |
| **App activity > App interactions** (ads seen and tapped, by AdMob) | Yes | Yes (Google AdMob) | No | Advertising or marketing; Analytics; Fraud prevention, security and compliance |
| **App info and performance > Crash logs, Diagnostics** (by AdMob) | Yes | Yes (Google AdMob) | No | Analytics; Fraud prevention, security and compliance |
| **Device or other IDs** (advertising ID, by AdMob) | Yes | Yes (Google AdMob) | No | Advertising or marketing; Analytics; Fraud prevention, security and compliance |
| **Financial info > Purchase history** (purchase records checked by our server) | Yes | No | No | App functionality; Fraud prevention, security and compliance |
| **Device or other IDs** (also: the game's random install id, sent with purchase checks) | Yes | No | No | Fraud prevention, security and compliance |

Not collected: name, email, user IDs, address, phone, precise location,
contacts, messages, photos, audio, files, calendar, health, web browsing,
search history, installed apps.

**Is data processed ephemerally?** No. Purchase checks keep the gem-pack
purchase token and the random install id for up to 400 days (so one purchase
can't be redeemed twice); ad data is held by Google.

(Google's form has one row per data type: "Device or other IDs" appears twice
in the table above only to show both sources; select it once, with both
purposes, as collected and shared.)

## Monetize > Products
In-app products, all managed (one-time), ids must match exactly:

| Product id | Name | Type in the game | Suggested price (USD) |
|---|---|---|---|
| `gems_100` | Pouch of Gems | Consumable (the game consumes it) | 0.99 |
| `gems_550` | Sack of Gems | Consumable | 4.99 |
| `gems_1200` | Chest of Gems | Consumable | 9.99 |
| `unlock_all` | Unlock Everything | Non-consumable (acknowledged, restorable) | 19.99 |

---

# Apple App Store Connect

## App Information > Age rating

(Apple's questionnaire, updated in 2025; choose the answer closest to these.)

- **Cartoon or fantasy violence:** Frequent / intense is the honest answer for
  constant combat, but it is mild in nature (no blood). If the form separates
  frequency and intensity: Frequent, Mild.
- **Realistic violence:** None.
- **Prolonged graphic or sadistic realistic violence:** None.
- **Profanity or crude humour:** None.
- **Mature or suggestive themes:** None.
- **Horror / fear themes:** None.
- **Medical or treatment information:** None.
- **Alcohol, tobacco or drug use or references:** None.
- **Simulated gambling:** None.
- **Sexual content or nudity:** None.
- **Contests:** None.
- **Unrestricted web access:** No.
- **User-generated content / messaging and chat:** No.
- **Advertising:** Yes.
- **In-app purchases / loot boxes:** In-app purchases yes; loot boxes no.
- **Parental controls / age assurance:** No.

Expected result: **9+**.

## App Information > Content rights
**Does your app contain, show or access third-party content?** Yes: licensed
art (Tiny Swords and Items packs). Confirm you have the rights (item 8 checks
the licences).

## App Information > Trader status (EU Digital Services Act)
**Trader.** The game earns money from ads and purchases. The business address,
phone and email entered here are shown on the EU App Store page:
[BUSINESS NAME], [BUSINESS ADDRESS], [CONTACT EMAIL], business phone.

## App Privacy > Privacy policy URL
[WEBSITE]/privacy

## App Privacy > Data collection

**Do you or your third-party partners collect data from this app?** Yes.

| Data type | Purposes | Linked to the user's identity? | Used for tracking? |
|---|---|---|---|
| **Location > Coarse Location** | Third-Party Advertising; Analytics | No | Yes |
| **Identifiers > Device ID** (IDFA, only if the player allows tracking) | Third-Party Advertising; Analytics | No | Yes |
| **Usage Data > Product Interaction** | Third-Party Advertising; Analytics | No | Yes |
| **Usage Data > Advertising Data** | Third-Party Advertising; Analytics | No | Yes |
| **Diagnostics > Crash Data, Performance Data, Other Diagnostic Data** | Analytics | No | No |
| **Purchases > Purchase History** (our purchase check) | App Functionality | No | No |
| **Identifiers > Device ID** (also: the game's random install id, sent with purchase checks) | App Functionality | No | No |

Not collected: contact info, health and fitness, financial info, precise
location, sensitive info, contacts, user content, browsing history, search
history, other data.

"Tracking" in Apple's sense: AdMob may combine ad data with data from other
companies' apps for advertising. The game asks permission first (App Tracking
Transparency prompt); if the player declines, the IDFA is not used.

## App Store Connect > App Review information
- **Sign-in required:** No.
- **Notes for the reviewer:** "No account needed. Ads are optional rewarded
  ads: they appear as an offer card during a run and as a revive offer after
  dying. In-app purchases are in Shop > Gems. Restore Purchases is on the
  Gems tab. Privacy Options (ad consent) are in Settings for players in the
  EU/UK."
- **Contact:** your name, phone, [CONTACT EMAIL].

## Export compliance (encryption)
The game only uses standard encryption built into iOS (HTTPS for ads and
purchases). Answer **"No"** to using non-exempt encryption, and add
`ITSAppUsesNonExemptEncryption = NO` to the app's Info.plist (can be set in the
iOS export) so Apple stops asking on every upload.

## In-App Purchases
Same four product ids as Google Play: `gems_100`, `gems_550`, `gems_1200`
(type **Consumable**) and `unlock_all` (type **Non-Consumable**). Each needs a
display name, description, price tier and a review screenshot (the Gems tab of
the Shop works).

## Advertising identifier and SKAdNetwork
The AdMob plugin adds the tracking prompt text
(`NSUserTrackingUsageDescription`) to the app at export. Whether it also adds
Google's SKAdNetwork ids without any mediation networks turned on is to be
checked in the iOS work (item 6); Google's list must be in the app's Info.plist.
