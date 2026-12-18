# Orion Player dev APK

The `dev` branch builds `com.orion.player` against the Render API. Its signed APK uses a **separate dev keystore** in the GitHub `development` environment. The production keystore and production environment remain restricted to `main`.

Because the package name is the same, dev and production APKs cannot coexist on one Android device. Android will not update an installation signed with the old dev key or the production key using the new dev key. Uninstall the old app on test devices before installing the first APK from this new dev keystore. Keep this new dev keystore for all later dev updates.

## Create and back up the dev key

In a trusted interactive terminal:

```bash
./scripts/create-dev-keystore.sh
```

This creates `~/.config/orion-player/dev/orion-player-dev.p12` outside the repository, alias `orion-player-dev`, using a 4096-bit RSA key valid for 10,950 days. `keytool` prompts for the password without putting it in shell history. Use the same password for the store and key. Back up the .p12 in an encrypted organization vault and record its alias/password there. Do not use the older ignored `dev-signing/orion-dev-update.jks` for this workflow.

Display and record the public fingerprint:

```bash
keytool -list -v -keystore "$HOME/.config/orion-player/dev/orion-player-dev.p12" -alias orion-player-dev
```

Copy the `SHA256:` value.

## GitHub and Render setup

In `AnshikaTrivedii/Cms_android_player`, create a `development` GitHub environment with required reviewers and restrict it to the `dev` branch. Set these **environment secrets**:

| Secret | Value |
| --- | --- |
| `ORION_DEV_KEYSTORE_BASE64` | Base64 encoding of the new .p12 bytes |
| `ORION_DEV_STORE_PASSWORD` | New dev keystore password |
| `ORION_DEV_KEY_ALIAS` | `orion-player-dev` |
| `ORION_DEV_KEY_PASSWORD` | Same password for the PKCS12 key |

Set the `development` **environment variable** `ORION_DEV_CERT_SHA256` to the new public fingerprint. The workflow verifies this value against the finished APK before uploading it.

The following commands pass the keystore and passwords directly to GitHub without showing them or creating Base64/password files:

```bash
DEV_REPO=AnshikaTrivedii/Cms_android_player
DEV_KEYSTORE="$HOME/.config/orion-player/dev/orion-player-dev.p12"
base64 < "$DEV_KEYSTORE" | gh secret set ORION_DEV_KEYSTORE_BASE64 --env development -R "$DEV_REPO"
printf '%s' orion-player-dev | gh secret set ORION_DEV_KEY_ALIAS --env development -R "$DEV_REPO"
bash -c 'read -r -s -p "Dev keystore password: " p </dev/tty; printf "\n" >&2; printf "%s" "$p" | gh secret set ORION_DEV_STORE_PASSWORD --env development -R AnshikaTrivedii/Cms_android_player; printf "%s" "$p" | gh secret set ORION_DEV_KEY_PASSWORD --env development -R AnshikaTrivedii/Cms_android_player; unset p'
gh variable set ORION_DEV_CERT_SHA256 --env development -R "$DEV_REPO" --body 'PASTE_PUBLIC_DEV_SHA256_HERE'
```

Set `PLAYER_RELEASE_CERT_SHA256` on the **Render dev backend** to the same new dev fingerprint and apply the environment change there. The backend verifies one signer and the `com.orion.player` package. Its release versionCode must exceed previously activated dev releases.

## Build and download

The workflow file must be present on both `main` (so GitHub shows its manual run button) and `dev` (so the selected branch runs that version). Open **Actions → Build Orion dev APK → Run workflow**, select **dev**, and submit. Approve the `development` environment when prompted. Download `orion-player-dev-apk` from the successful run's **Artifacts** section. The workflow does not upload or activate the APK in the Render CMS.

Or use GitHub CLI:

```bash
gh workflow run dev-apk.yml --ref dev -R AnshikaTrivedii/Cms_android_player
gh run list --workflow dev-apk.yml -R AnshikaTrivedii/Cms_android_player --limit 5
```

The dev `versionCode` starts at 73. Increase it before every later accepted dev release. After accepting the APK, tag the source commit with `dev-player-v<versionCode>` and push the tag. The build script checks that future versionCodes exceed all such tags.

Local debug builds remain `./gradlew :app:assembleDebug` and need no dev signing values. A local signed dev build uses the four `ORION_DEV_*` signing variables, `ORION_DEV_CERT_SHA256`, and `./scripts/build-dev-apk.sh`.
