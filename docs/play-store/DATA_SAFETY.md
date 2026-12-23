# Play Console answers: Data safety and App content

These are draft answers for Play Console → **Policy and programs → App content**. They're based on the code at commit `6768cba` and Google's ML Kit data disclosure (last updated May 14, 2025). Re-check them if you add networking, analytics, crash reporting, ads or accounts.

## Why the app declares any data at all

Tindify's own code never goes online. The release build still has the `INTERNET` permission, added by Google ML Kit (receipt text and barcode scanning). ML Kit sends Google diagnostics. Play counts data sent off the device by an SDK in your app as data your app collects, so it has to be declared.

What stays on the device is **not** "collected" in Play's terms, and doesn't go on the form. That covers store records, customers, suppliers, sales, receipt photos, recognized text and the PIN hash.

---

## Section 1: Data collection and security

| Question | Answer |
|---|---|
| Does your app collect or share any of the required user data types? | **Yes** (ML Kit diagnostics) |
| Is all of the user data collected by your app encrypted in transit? | **Yes** (ML Kit uses HTTPS) |
| Do you provide a way for users to request that their data is deleted? | **No.** Tindify has no accounts and no server of its own. The only data that leaves the device is ML Kit's diagnostics, which go to Google, and we can't delete Google's copy. Users delete their own data in the app or by clearing its storage. |

Play may also ask for a **delete-account URL**. That's required only for apps that create accounts. Tindify doesn't, so leave it blank or answer that the app has no accounts.

## Section 2: Data types

Mark **only** these two. Leave every other type unchecked, including Personal info, Financial info, Photos and videos, Contacts and Location: that data stays on the device.

### App info and performance → **Diagnostics**

| Question | Answer |
|---|---|
| Collected | **Yes** |
| Shared | **No.** Google receives it as the SDK provider. ML Kit's disclosure says it doesn't pass the data to third parties. |
| Processed ephemerally? | **No** |
| Required or optional? | **Required.** Users can't turn it off inside the app. |
| Purpose | **Analytics.** Optionally also **App functionality**, if Play rejects Analytics alone. |

### Device or other IDs → **Device or other IDs**

| Question | Answer |
|---|---|
| Collected | **Yes** (ML Kit's per-installation identifier) |
| Shared | **No** |
| Processed ephemerally? | **No** |
| Required or optional? | **Required** |
| Purpose | **Analytics** |

**Why not "Crash logs":** ML Kit sends error codes and performance metrics, not crash reports. Tindify has no crash reporter such as Crashlytics.

## Section 3: Other App content forms

| Form | Answer |
|---|---|
| **Privacy policy** | The public URL where you host `PRIVACY_POLICY.md` (see "Hosting" below) |
| **Ads** | **No**, the app contains no ads |
| **App access** | **All functionality is available without special access.** There's no login. An optional PIN can be skipped, so reviewers don't need credentials. |
| **Content rating** | Category: **Utility, productivity, communication or other**. Answer **No** to violence, sexual content, language, controlled substances, gambling and user interaction or sharing between users. Expected rating: Everyone / PEGI 3. |
| **Target audience** | **18 and over.** It's a business tool. Not designed for children. |
| **News app** | **No** |
| **Government app** | **No** |
| **Financial features** | **None.** It's a bookkeeping tool: no loans, payments, banking or crypto. Answer that the app offers no financial services. |
| **Health apps** | **No** |
| **Data safety** | As in sections 1 and 2 above |

## Points to check before submitting

1. **Do ML Kit's bundled models send image content?** Google's disclosure lists only metadata (image format and size, timing, error codes) and doesn't say pixels or text are sent. The text and barcode recognizers in this build run on the device. If Google's documentation ever says content is sent, add **Photos and videos → Photos** and update the privacy policy.
2. **Android Auto Backup stays on** (decided 2026-12-23; it's the default, and the manifest doesn't set `android:allowBackup`). Android may copy the database, including customer names and contacts, into the owner's own Google Drive backup, so owners get their records back on a new phone. That's the system's backup under the user's account, and Play generally doesn't count it as your app collecting data. The privacy policy's "Android device backup" section describes it.
3. **Fill in the placeholders** in the privacy policy: developer name and contact email. Play shows the contact email publicly on the store listing.

## Hosting the privacy policy

Play needs a public, non-PDF web page that's reachable without login. Options:
- **GitHub Pages** from this repo's `docs/` folder. The repo must be public, or use a separate public repo.
- **Google Sites:** free; paste the text in.
- **Any site you own**, e.g. `yourdomain.com/tindify/privacy`.
