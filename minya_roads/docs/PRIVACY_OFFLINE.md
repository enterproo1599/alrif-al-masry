# Privacy & Offline Compliance — Minya Roads

**App:** مدقات غرب غرب المنيا (`com.minya.roads`) · v1.0.0
**Scope:** Android app + local WebView UI (`app/assets/index.html`, `core.js`, `app.js`)
**Status:** Draft compliance note, 2026-12-03. Native source is not present in this checkout; native items are verified against `AndroidManifest.xml` and the native plan in `PROJECT.md` §3/§6 and must be re-checked in the built APK.

## 1. Privacy model

The app is a single-device, offline project register. Project data never leaves the device unless the user explicitly exports or shares a file. There is no account server, no synchronization service, no analytics, no advertising, no crash reporter, and no remote configuration.

Evidence:
- `AndroidManifest.xml` declares **no `android.permission.INTERNET`**.
- No Firebase/analytics/ads SDK, no remote script, font, tile, or API URL in the UI.
- Maps are drawn locally on Canvas; roads, sections, tests, PDFs, CSV, KML, and the original HTML are bundled under `app/assets/`.
- `android:usesCleartextTraffic="false"` blocks cleartext HTTP if networking is ever added by mistake.

## 2. Data stored locally

| Data | Location | Notes |
|---|---|---|
| Sections, tests, settings, metadata | app-private `filesDir/state.json` via native `saveState`/`loadState` | Primary native store; survives restarts |
| Same state (mirror) | WebView `localStorage["minya.state.v3"]` | Offline fallback/mirror used by `app.js` |
| Session flag | native `SharedPreferences` + `localStorage["minya.session"]` | `1` after PIN login; guest sessions are not persisted |
| PIN | native `SharedPreferences` (intended: salted hash) + `localStorage["minya.pin"]` and `state.settings.pin` (current web fallback: plaintext) | See §7 — main gap |
| Last KMZ link name/time, user name | `state.settings` and native `SharedPreferences` | Display/status only |
| Road geometry, 778 official sections | read-only APK assets (`data.js`, `assets/sources/`) | Shipped with the app, not user data |
| KMZ / CSV / JSON exports | Downloads via MediaStore, or user-selected SAF document | Public after export; see §5–§6 |

No contacts, SMS, call logs, camera, microphone, photos, or device identifiers are collected. Vibration is the only non-data permission.

## 3. Network, third parties, and OS services

- No app server and no telemetry endpoint exists; the app cannot open a socket without the INTERNET permission.
- Fonts, styles, scripts, source PDFs, and KMZ icons are local assets, not CDN loads.
- `<queries>` only exposes PDF viewers and share targets to the app; it does not grant data access.
- Caveats outside the app's own code: a SAF provider chosen by the user (e.g. Google Drive) may upload the linked KMZ to that provider, and Android device backup may copy app-private data to the user's Google account. See §6.

## 4. SAF permissions (KMZ link/import/export)

All user-file access goes through the Storage Access Framework:
- **Link KMZ:** `ACTION_CREATE_DOCUMENT` / `ACTION_OPEN_DOCUMENT`, then `takePersistableUriPermission(uri, FLAG_GRANT_READ_URI_PERMISSION | FLAG_GRANT_WRITE_URI_PERMISSION)`. The persisted `content://` URI is scoped to that one document, not to a folder or all storage.
- **Import:** read-only grant for `.kmz`/`.kml`; parsed in memory and merged or replaced after explicit confirmation.
- **Export:** `ACTION_CREATE_DOCUMENT` for a user-chosen location, or MediaStore `Downloads` for default "Minya_Roads.kmz" / CSV / backup files.
- **Unlink:** releases the persisted grant and stops automatic writes.
- Only the URI the user picked is written. Auto-sync rewrites that same document after a local edit; it never scans or writes other files.
- Legacy `READ/WRITE_EXTERNAL_STORAGE` is capped at `maxSdkVersion="28"`, is not needed on API 29+ (scoped storage/SAF), and should be removed if API 24–28 support is dropped.

## 5. Location permission

- `ACCESS_FINE_LOCATION` / `ACCESS_COARSE_LOCATION` are declared. There is **no** `ACCESS_BACKGROUND_LOCATION`, no foreground service, and no geofencing.
- The permission is requested only after the user taps **"موقعي"** on the map; the WebView calls `navigator.geolocation.getCurrentPosition(...)` for a single fix.
- The fix is held in memory (`gpsPos`) to draw a marker and is not written to `state.json`, logs, analytics, or exports.
- If permission is denied, the map and all project functions continue to work.

## 6. Sharing, backup, retention, and deletion

**Sharing.** PDFs and bundled sources are exposed through `SourceProvider` (`content://com.minya.roads.files/...`), declared `android:exported="false"` with `grantUriPermissions="true"`. Sharing uses a temporary per-URI read grant via the system chooser; no folder is exposed and no write grant is needed. Exported KMZ/CSV/JSON files are written to Downloads (MediaStore) or the SAF destination and become ordinary user files once written.

**Backup/restore.** In-app backup exports the full `state` object as JSON and imports it with "merge" or "replace"; replace also replaces `settings` (including the PIN field). Android auto backup is currently **enabled** (`android:allowBackup="true"`), so app-private files may be copied to the user's cloud backup if the device has backup enabled.

**Retention.** Data has no automatic expiry and is kept until the user acts.
- **Logout:** clears the session flag only; project data, PIN, and KMZ link remain.
- **Reset sections:** returns official sections to the 778 shipped CSV rows and discards app/imported sections; tests remain.
- **Clear tests:** deletes all test records; sections remain.
- **Uninstall:** removes app-private `state.json`, `SharedPreferences`, and WebView `localStorage` (subject to Android auto backup/restore). Files already exported to Downloads or a cloud provider remain and must be deleted by the user.
- There is no server-side copy to delete and no remote wipe.

## 7. Security notes

- **PIN:** the native layer is expected to store a per-device random salt and a slow hash (PBKDF2-HMAC-SHA256 or stronger), never the 4-digit PIN, and to compare in constant time. The web fallback currently keeps the PIN in `localStorage["minya.pin"]` and `state.settings.pin` in plaintext; native `setPin` receives the raw PIN. This must be fixed before release.
- **Access control is weak by design:** the default PIN is `2026`, it is shown on the login hint, and "استكشاف سريع بدون رمز" enters the app as a guest. The PIN deters casual viewing, not a determined person with the unlocked device.
- **URI scoping:** `SourceProvider` should resolve only known asset paths, reject `..`/encoded traversal, and return `openFile`/`openAssetFile` only for a whitelist. Verify `android:exported="false"` and that share intents add only `FLAG_GRANT_READ_URI_PERMISSION`.
- **Export flags:** no `FLAG_GRANT_WRITE_URI_PERMISSION` on share intents; no `MODE_WORLD_READABLE/WRITABLE`; no file-path URIs (`file://`) in intents.
- **Transport:** `usesCleartextTraffic="false"`; with no INTERNET permission the app cannot exfiltrate data on its own. Keep both properties in future releases.
- **Input handling:** KML text is XML-escaped (`xmlEsc`) and CDATA is sanitized before export; imported JSON/KML is parsed without `eval`. Still validate imported company/road/note lengths to avoid UI abuse or oversized states.
- **WebView:** load only `file:///android_asset/index.html`; disable remote navigation, mixed content, and unnecessary JS bridge surface. Do not add `addJavascriptInterface` to third-party pages.

## 8. بيانات الخصوصية للمستخدم (Arabic user-facing statement)

**الخصوصية والعمل دون إنترنت**

يعمل تطبيق «مدقات غرب غرب المنيا» بالكامل على جهازك دون إنترنت. تُحفظ القطاعات والاختبارات وإعدادات الدخول في مساحة التطبيق الخاصة على الجهاز فقط، ولا تُرسل إلى أي خادم، ولا يستخدم التطبيق إعلانات أو أدوات تتبّع أو تحليلات. لا يطلب التطبيق صلاحية الإنترنت أصلًا.

لا يُستخدم موقعك إلا عند ضغطك على زر «موقعي» لعرض نقطة على الخريطة، ولا تتم متابعة الموقع في الخلفية. ملفات KMZ وCSV والنسخ الاحتياطية لا تُنشأ إلا بأمر منك، وتُحفظ في المكان الذي تختاره أنت (مثل Downloads أو Google Drive). عند المشاركة تُمنح صلاحية قراءة مؤقتة لملف واحد فقط.

تسجيل الخروج لا يمسح بيانات المشروع. حذف التطبيق يزيل بياناته الداخلية، لكن الملفات التي صدّرتها تبقى في مجلد التنزيلات أو خدمة التخزين التي اخترتها ويجب حذفها بنفسك. النسخ الاحتياطي الذي يُنشئه التطبيق يحتوي على بيانات المشروع والإعدادات، فاحفظه في مكان آمن. لحماية أفضل، غيّر رمز الدخول الافتراضي فور التثبيت.

## 9. Compliance checklist and open risks

| Item | State | Action |
|---|---|---|
| No INTERNET permission / no server | Pass (manifest) | Keep; re-check merged manifest |
| No analytics/ads/trackers | Pass (source scan) | Re-scan APK dependencies before release |
| Local-only data | Pass | Document `state.json` in device storage settings |
| SAF scoped read/write | Planned, verify native | Test `takePersistableUriPermission`, unlink release |
| Location on demand only | Pass (JS path) / verify native grant | Test deny + revoke; confirm no background permission |
| Provider URI scoping | Planned, native source absent | Code review `SourceProvider`; add traversal tests |
| PIN hashing | **Fail in web fallback** | Remove plaintext PIN from localStorage/state; hash natively only |
| Backup contains secrets / cloud backup | **Risk** | Set `allowBackup="false"` or add `dataExtractionRules` excluding PIN/state; strip PIN from JSON backup |
| Default PIN / guest bypass | **Risk** | Force PIN change on first run or remove guest entry for sensitive data |
| Cleartext disabled | Pass | Keep `usesCleartextTraffic="false"` |

**Release recommendation:** do not ship until the PIN plaintext and auto-backup issues are resolved, and until `SourceProvider` and SAF write behaviour are verified in the native build. Exported backups must be treated as confidential project documents.
