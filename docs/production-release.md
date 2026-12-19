# Orion Player production APK

The package ID is `com.orion.player`. Production APKs are signed with one long-lived key. Keep that key for every update; losing it prevents Android from installing a new APK over an existing installation. Debug builds use Android's normal debug signing and need no production credentials.

## One-time keystore setup

On a trusted machine with a JDK and Android SDK, run:

```bash
./scripts/create-production-keystore.sh
```

The default file is `~/.config/orion-player/release/orion-player-prod.p12`, outside this repository. An absolute path can be passed as the sole argument. The script uses `keytool` to generate a 4096-bit RSA key, alias `orion-player-prod`, with a 10,950-day validity period. `keytool` prompts for the password in the terminal; do not pass it as a command argument. For this PKCS12 file, use the same password for the keystore and key. The script refuses to overwrite an existing keystore.

Back up the **actual .p12 file** to a restricted organization password vault or encrypted backup with recovery access for at least two release custodians. Store its alias and password in that vault as separate secure entries. Test restoring the backup before releasing. Never commit the keystore, a Base64 copy, passwords, or generated credential files. The existing ignored `keystore.properties` is not used for production signing.

Display and record the certificate fingerprint; `keytool` prompts for the password:

```bash
keytool -list -v -keystore "$HOME/.config/orion-player/release/orion-player-prod.p12" -alias orion-player-prod
```

Copy the `SHA256:` value. Colons and letter case are accepted by the backend; the release script displays it as 64 lowercase hexadecimal characters.

## GitHub protected release setup

The player repository is `AnshikaTrivedii/Cms_android_player`. Create a GitHub environment named `production` with required reviewers and restrict it to the protected release branch. Grant secret and workflow management only to release custodians. The manually dispatched [production workflow](../.github/workflows/production-apk.yml) reads these **environment secrets**:

| Secret | Value |
| --- | --- |
| `ORION_RELEASE_KEYSTORE_BASE64` | Base64 encoding of the original .p12 bytes |
| `ORION_RELEASE_STORE_PASSWORD` | Keystore password |
| `ORION_RELEASE_KEY_ALIAS` | `orion-player-prod` |
| `ORION_RELEASE_KEY_PASSWORD` | Key password (same as keystore password for PKCS12) |

Also set the player repository's `production` **environment variable** `ORION_RELEASE_CERT_SHA256` to the recorded fingerprint. The workflow refuses to upload an APK signed by another certificate.

With GitHub CLI authenticated as a release custodian, enter the secrets without putting password values in shell history or writing Base64 to a file:

```bash
PLAYER_REPO=AnshikaTrivedii/Cms_android_player
KEYSTORE="$HOME/.config/orion-player/release/orion-player-prod.p12"
base64 < "$KEYSTORE" | gh secret set ORION_RELEASE_KEYSTORE_BASE64 --env production -R "$PLAYER_REPO"
printf '%s' orion-player-prod | gh secret set ORION_RELEASE_KEY_ALIAS --env production -R "$PLAYER_REPO"
read -r -s -p 'Keystore password: ' ORION_PASSWORD; printf '\n'
printf '%s' "$ORION_PASSWORD" | gh secret set ORION_RELEASE_STORE_PASSWORD --env production -R "$PLAYER_REPO"
printf '%s' "$ORION_PASSWORD" | gh secret set ORION_RELEASE_KEY_PASSWORD --env production -R "$PLAYER_REPO"
unset ORION_PASSWORD
gh variable set ORION_RELEASE_CERT_SHA256 --env production -R "$PLAYER_REPO" --body 'PASTE_PUBLIC_SHA256_FINGERPRINT_HERE'
```

The fingerprint is public certificate metadata; replace the placeholder with the value from `keytool`. Do not paste a password into chat, a command line, or a log.

In the backend repository `AnshikaTrivedii/Digital-Signage-Orion`, set the `production` **environment variable** `PLAYER_RELEASE_CERT_SHA256` to the same fingerprint, then run its [Deploy Orion production workflow](https://github.com/AnshikaTrivedii/Digital-Signage-Orion/blob/main/.github/workflows/deploy-aws.yml) so AWS receives the value:

```bash
BACKEND_REPO=AnshikaTrivedii/Digital-Signage-Orion
gh variable set PLAYER_RELEASE_CERT_SHA256 --env production -R "$BACKEND_REPO" --body 'PASTE_PUBLIC_SHA256_FINGERPRINT_HERE'
gh workflow run deploy-aws.yml --ref main -R "$BACKEND_REPO"
gh run list --workflow deploy-aws.yml -R "$BACKEND_REPO" --limit 5
```

Wait for that workflow to finish successfully before uploading an APK to Orion CMS. It deploys infrastructure and services, not the player APK.

## First APK and updates

The [app Gradle file](../app/build.gradle.kts) contains the production `versionCode`. Before **each** later production release, increase it above the code of every previously released APK. Update `versionName` as appropriate. The release script compares the built code to all `player-v<versionCode>` Git tags, so retain and fetch production tags. The first release has no such tag.

Commit and review the source change, including the version bump. Run the protected workflow from the release branch:

```bash
gh workflow run production-apk.yml --ref main -R AnshikaTrivedii/Cms_android_player
gh run list --workflow production-apk.yml -R AnshikaTrivedii/Cms_android_player --limit 5
```

After required environment approval, download the `orion-player-production-apk` artifact from the successful run. The workflow runs `./gradlew :app:assembleRelease`, `apksigner verify --print-certs`, and checks one signer, the pinned fingerprint, `com.orion.player`, increasing `versionCode`, and APK size below 200 MB. It does not deploy or activate the APK in Orion CMS.

After accepting an APK as a production release, tag its source commit and push the tag so the next build enforces a higher code:

```bash
RELEASE_VERSION_CODE=72  # replace with the verified APK versionCode
RELEASE_COMMIT_SHA=$(git rev-parse HEAD)  # use the commit that built the accepted APK
git tag "player-v$RELEASE_VERSION_CODE" "$RELEASE_COMMIT_SHA"
git push origin "player-v$RELEASE_VERSION_CODE"
```

Do this once for each accepted release, including the first. Avoid moving or deleting production tags.

For a local verification on a trusted release machine, set `ORION_RELEASE_KEYSTORE_PATH` to the absolute backup path, `ORION_RELEASE_KEY_ALIAS=orion-player-prod`, `ORION_RELEASE_STORE_PASSWORD` and `ORION_RELEASE_KEY_PASSWORD` through a secure credential manager or silent `read -r -s` prompts, and set `ORION_RELEASE_CERT_SHA256` to the recorded fingerprint. Then run:

```bash
./scripts/build-production-apk.sh
```

The script calls `./gradlew :app:assembleRelease` and verifies `app/build/outputs/apk/release/app-release.apk`. `ANDROID_HOME` or `ANDROID_SDK_ROOT` must point to an SDK with build-tools 35.0.0. A plain `./gradlew :app:assembleDebug` still needs no release signing variables.
