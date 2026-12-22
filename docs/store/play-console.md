# brwsr — Play Console answers

Written 22 December 2026 from the code in this repository. Texts to paste are in
`fastlane/metadata/android/en-US/`; the privacy policy is `privacy-policy.md`.

| | |
|---|---|
| Application ID | `dev.aarso.brwsr`. **Permanent once uploaded.** See decision 1 |
| Version | `0.1.0`, version code `1` |
| Android versions | 8.0 and up (min 26), targets 36, which Play has required since 31 August 2026 |
| Category | Tools (Communication is the other fit) |
| Contact email | `brwsr@asystemofcells.com` |
| Website | `https://asystemofcells.com/brwsr` |
| Privacy policy | `https://asystemofcells.com/brwsr/privacy` |

The mailbox, website page and policy page have to exist before you submit. None was checked.

## Decisions before the first upload

1. **Application ID.** The code says `dev.aarso.brwsr`; the other apps are `com.asoc.<name>`, and
   PR #3 proposed `com.asoc.brwsr`. It is one line, `applicationId` in `app/build.gradle.kts`,
   plus the package name in the privacy policy. It can never change after the first upload.
2. **Seeded sites.** With nothing open and no history, the wall shows Wikipedia, DuckDuckGo,
   Hacker News, GitHub, Reddit, YouTube, Internet Archive and The Verge. Keep, trim or empty the
   list (`TopSites.seeds`).

## App access

All functionality is available without special access. There are no accounts.

## Data safety

Google's form counts anything the **app** sends off the phone as collected, whoever receives it.
Pages the user opens in the browser are "the open web" and are not declared.

| Question | Answer |
|---|---|
| Does the app collect or share any of the required data types? | **Yes** |
| Which | **App activity > In-app search history**: the words typed in the address bar go to the chosen search engine for suggestions |
| Collected or shared | Collected. Not shared: the user starts it and expects it to reach that engine |
| Processed ephemerally | No. The engine decides how long it keeps them |
| Required or optional | Optional: Settings, Suggestions while typing |
| Purpose | App functionality |
| Web browsing history | Not declared. History stays on the phone |
| Encrypted in transit | Yes. Everything the app itself sends is https |
| Can users ask for deletion | No account and nothing held by us. Clear browsing data is on the phone |
| Ads, advertising ID | No |

If you switch suggestions off by default, the first answer is still Yes: the feature is there.

## Permissions

| Permission | Why |
|---|---|
| `INTERNET` | Pages, filter lists, suggestions |
| `ACCESS_NETWORK_STATE` | WebView tells pages whether the phone is online |
| `WRITE_EXTERNAL_STORAGE`, up to Android 9 | Saving downloads. Android adds the matching read permission by itself |

No permission needs a declaration form. The signed-release workflow prints the list from the
built APK in its summary; it also shows one that AndroidX adds, ending in
`DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`, which is internal.

## Content rating and audience

- Target audience: **18 and over**. Not designed for children.
- Answer **Yes** to unrestricted internet access: this is a general browser. Do not use the
  house "every question No" row. The rating service sets the result.
- The app has no user-to-user features and hosts no content.
- News, COVID, government, financial, health: No.
- If a reviewer asks: it is a general web browser, not a wrapper around one site.

## Images still needed

`icon.png` (512 px) is in place. Missing: `featureGraphic.png`, 1024 x 500, no transparency, and 2
to 8 phone screenshots. Suggested: the wall with six pages open, a page with only the orb, the
address bar with matches, read mode, a site recoloured, desktop mode with the puck. Use a phone
with no private history or signed-in pages in view.

## Order of work

1. Settle the two decisions above.
2. Save the four `ANDROID_…` secrets and run **Signed release (Play upload)** from Actions.
3. Go through `DEVICE_CHECKS.md` with the APK from that run. Uninstall the `brwsr-latest` debug
   build first; it is signed with a different key.
4. Publish the policy page, make the images, fill in the form, upload the AAB to a closed test.
5. A personal developer account needs 12 testers for 14 days before production.
