# Minya Roads — No-Gradle ARM64 Build Runbook

Target: `com.minya.roads` on Samsung SM-T505N (Android 12 / API 31, ARM64).
Reference implementation: `/root/workspace/touchguard/build.sh` (known-good).
Status note: at the time of writing, `minya_roads/build.sh` and `app/src/` are
**missing**; the commands below are the expected build contract, adapted from
touchguard. Do not run until the Java sources exist. `tools/verify_apk.sh` and
`tools/adb_install.sh` are present and should be used after packaging.

## 1. Fixed toolchain paths (ARM64 host)

```bash
SDK_JAR=/tmp/android-31/android.jar
JAVA_HOME=/tmp/jre21/usr/lib/jvm/java-21-openjdk-arm64
JAVA=$JAVA_HOME/bin/java
KEYTOOL=$JAVA_HOME/bin/keytool
ECJ_JAR=/tmp/tools/usr/share/java/eclipse-ecj-3.16.0.jar
DX_JAR=/tmp/tools/usr/lib/android-sdk/build-tools/debian/lib/dx.jar
AAPT=/tmp/tools/usr/bin/aapt
ZIPALIGN=/tmp/tools/usr/bin/zipalign
APKSIGNER_JAR=/tmp/tools/usr/share/java/apksigner-31.0.2.jar
APKSIG_JAR=/tmp/tools/usr/share/java/apksig-0.9.jar
```

Required environment for `aapt` and `zipalign` (Debian ARM64 libraries):

```bash
export LD_LIBRARY_PATH="/tmp/tools/usr/lib/aarch64-linux-gnu/android:/tmp/tools/usr/lib/aarch64-linux-gnu:/tmp/tools/usr/lib"
```

Without this, `aapt` fails with `error while loading shared libraries:
libaapt.so.0`. `dx` is 1.16 and only accepts Java 7/8 class files; ECJ must
compile with `-source 1.7 -target 1.7 -bootclasspath "$SDK_JAR"`.

## 2. Project paths

```bash
ROOT=/root/workspace/minya_roads
APP=$ROOT/app
MANIFEST=$APP/AndroidManifest.xml
RES=$APP/res
ASSETS=$APP/assets
SRC=$APP/src
PKG=com.minya.roads
OUT=$ROOT/build
```

`build/` holds intermediates and `MinyaRoads.apk`. The manifest package is
`com.minya.roads`; `R.java` must be generated at
`gen/com/minya/roads/R.java`, and Java sources live under
`app/src/com/minya/roads/`.

## 3. Step-by-step build

Run from `$ROOT`, after `rm -rf gen classes dex && mkdir -p gen classes dex`.

1. **Generate resources / R.java**
   ```bash
   "$AAPT" package -f -m -J gen -M "$MANIFEST" -S "$RES" -I "$SDK_JAR"
   test -f gen/com/minya/roads/R.java
   ```
   The `-m -J` mode only generates `R.java`. If `-F` is supplied here it also
   writes a resource-only APK, as touchguard does; either form works.

2. **Compile with ECJ**
   ```bash
   "$JAVA" -cp "$ECJ_JAR" org.eclipse.jdt.internal.compiler.batch.Main \
     -encoding UTF-8 -source 1.7 -target 1.7 -bootclasspath "$SDK_JAR" \
     -d classes gen/com/minya/roads/R.java $(find "$SRC" -name '*.java')
   ```

3. **Dex with dx**
   ```bash
   "$JAVA" -cp "$DX_JAR" com.android.dx.command.Main \
     --dex --min-sdk-version 24 --output=dex/classes.dex classes/
   ```

4. **Package resources and assets**
   ```bash
   "$AAPT" package -f -M "$MANIFEST" -S "$RES" -A "$ASSETS" \
     -I "$SDK_JAR" -F "$OUT/base.apk"
   ```
   `-A "$ASSETS"` is mandatory for Minya Roads; touchguard has no assets and
   omits it. This packs `assets/index.html`, `js/`, `fonts/`, and `sources/`.

5. **Add classes.dex**
   ```bash
   ( cd dex && zip -q -r "$OUT/base.apk" classes.dex )
   ```
   Add `classes2.dex` etc. only if multidex is configured; this project is not.

6. **Align (before signing)**
   ```bash
   "$ZIPALIGN" -f 4 "$OUT/base.apk" "$OUT/aligned.apk"
   ```

7. **Sign**
   ```bash
   "$JAVA" -cp "$APKSIGNER_JAR:$APKSIG_JAR" com.android.apksigner.ApkSignerTool \
     sign --ks "$ROOT/debug.keystore" \
     --ks-pass pass:android --key-pass pass:android \
     --out "$OUT/MinyaRoads.apk" "$OUT/aligned.apk"
   ```

8. **Verify**
   ```bash
   "$JAVA" -cp "$APKSIGNER_JAR:$APKSIG_JAR" com.android.apksigner.ApkSignerTool \
     verify --verbose --print-certs "$OUT/MinyaRoads.apk"
   "$ZIPALIGN" -c -v 4 "$OUT/MinyaRoads.apk"
   "$AAPT" dump badging "$OUT/MinyaRoads.apk" | head -8
   ./tools/verify_apk.sh "$OUT/MinyaRoads.apk"
   ```

## 4. Signing and keystore handling

Touchguard generates `debug.keystore` on first build with alias
`androiddebugkey`, store/key password `android`, RSA 2048, validity 10000, and
`CN=Android Debug`. Minya Roads has no keystore yet. The safest update path is
to reuse one stable debug keystore for every release:

```bash
cp -n /root/workspace/touchguard/debug.keystore "$ROOT/debug.keystore"
```

Then sign with the same `--ks` alias and passwords above. Do **not** generate a
new keystore between updates: Android treats it as a different signer and
refuses updates. For a non-debug release, keep the keystore outside the repo and
feed passwords through environment variables (`--ks-pass env:KS_PASS`,
`--key-pass env:KEY_PASS`); never print or commit production secrets. The only
credentials documented here are the public touchguard debug defaults already
present in the script.

## 5. Common failures and fixes

| Symptom | Cause / fix |
|---|---|
| `aapt did not generate R.java` | Package name in manifest differs from expected `com/minya/roads`, or `-J gen` missing. Check `gen/` layout and manifest `package=`. |
| `aapt: error while loading shared libraries: libaapt.so.0` | `LD_LIBRARY_PATH` not exported. Use the exact value in section 1; test with `aapt version`. |
| `unsupported class file version 61/65` from dx | ECJ used Java 21 output. Recompile with `-source 1.7 -target 1.7` and `android.jar` bootclasspath; delete stale `classes/` first. |
| `duplicate resource` / `Resource ... already defined` | Duplicate name in `res/values/*.xml` or two density folders defining the same icon. Remove the duplicate or rename; run `rm -rf gen` before retrying. |
| Unicode / Arabic asset path errors | `aapt -A` is unreliable with non-ASCII filenames. Keep packaged asset names ASCII (current assets are), and copy/rename source PDFs/KML to ASCII names before adding them. |
| APK too large / host disk full | Current `app/assets` is ~5 MB; generated APKs should be tens of MB, not GB. Check `df -h /tmp`, `du -sh app/assets`, and avoid packing `uploads/`. |
| `classes.dex` absent from APK | Step 5 ran in the wrong directory or `dex/classes.dex` was not produced. Check `unzip -l build/base.apk | grep classes.dex`. |
| `zipalign` verification fails | Aligned after signing, or old `aligned.apk` reused. Always zip classes, then `zipalign -f 4`, then sign. |
| Signature mismatch / `INSTALL_FAILED_UPDATE_INCOMPATIBLE` | Installed app signed by a different key, or downgrade. Reuse the same keystore; otherwise `adb uninstall com.minya.roads` (wipes app data) then install. `adb install -r -d` only bypasses downgrade, not a signer mismatch. |
| `INSTALL_FAILED_INSUFFICIENT_STORAGE` | Tablet free space low. Remove old APKs; target has ~1.6 GB free but verify with `adb shell df -h /data`. |
| App starts then crashes | Missing asset (`assets/index.html`), manifest component mismatch, or R class not in APK. Run `adb logcat -d | grep -E 'FATAL|AndroidRuntime'`. |

## 6. Pre-flight checklist

- [ ] `app/AndroidManifest.xml`, `app/res`, `app/assets`, `app/src` exist.
- [ ] Java package under `app/src/com/minya/roads/` matches manifest.
- [ ] All tool paths from section 1 exist and are executable/readable.
- [ ] `LD_LIBRARY_PATH` set; `"$AAPT" version` and `"$JAVA" -version` succeed.
- [ ] Disk space available under `/tmp` and `build/`; old `build/` cleaned.
- [ ] Stable debug keystore selected; alias/passwords known.
- [ ] Tablet reachable (`build/adb_target`) and app data backed up before uninstall.
- [ ] `gen/`, `classes/`, `dex/`, `base.apk`, `aligned.apk` are disposable, never shipped.

## 7. Post-build checklist

- [ ] `apksigner verify --print-certs` reports the expected signer and no errors.
- [ ] `zipalign -c -v 4` passes.
- [ ] `aapt dump badging` shows `com.minya.roads`, version 1.0.0, minSdk 24, targetSdk 31.
- [ ] APK contains `classes.dex`, `resources.arsc`, `AndroidManifest.xml`, and all `assets/` files.
- [ ] `unzip -t` passes and `tools/verify_apk.sh` exits 0.
- [ ] Install/launch on SM-T505N; check login (PIN 2026), WebView assets, PDF open, and KMZ export.
- [ ] `adb logcat` has no `FATAL EXCEPTION` after first launch.
