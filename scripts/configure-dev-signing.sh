#!/usr/bin/env bash
set -euo pipefail

if [[ ! -t 0 ]]; then
  echo "Run this script in an interactive terminal to enter the dev keystore password." >&2
  exit 1
fi

repo="AnshikaTrivedii/Cms_android_player"
keystore_path="${1:-$HOME/.config/orion-player/dev/orion-player-dev.p12}"
if [[ ! -f "$keystore_path" ]]; then
  echo "Dev keystore not found: $keystore_path" >&2
  exit 1
fi
command -v gh >/dev/null || { echo "GitHub CLI is required." >&2; exit 1; }
command -v keytool >/dev/null || { echo "keytool is required." >&2; exit 1; }

read -r -s -p "Dev keystore password: " password </dev/tty
printf '\n' >&2
trap 'unset password' EXIT

details="$(ORION_DEV_PASSWORD="$password" keytool -list -v \
  -keystore "$keystore_path" -alias orion-player-dev -storepass:env ORION_DEV_PASSWORD)"
fingerprint="$(printf '%s\n' "$details" |
  sed -n 's/^[[:space:]]*SHA256: //p' | head -1 |
  tr -d ':[:space:]' | tr '[:upper:]' '[:lower:]')"
if [[ ! "$fingerprint" =~ ^[0-9a-f]{64}$ ]]; then
  echo "Could not read the dev certificate SHA-256." >&2
  exit 1
fi

umask 077
base64 < "$keystore_path" |
  gh secret set ORION_DEV_KEYSTORE_BASE64 --env development -R "$repo"
printf '%s' orion-player-dev |
  gh secret set ORION_DEV_KEY_ALIAS --env development -R "$repo"
printf '%s' "$password" |
  gh secret set ORION_DEV_STORE_PASSWORD --env development -R "$repo"
printf '%s' "$password" |
  gh secret set ORION_DEV_KEY_PASSWORD --env development -R "$repo"
unset password
gh variable set ORION_DEV_CERT_SHA256 --env development -R "$repo" --body "$fingerprint"

echo "Dev signing secrets and fingerprint set in the GitHub development environment."
echo "Dev certificate SHA-256: $fingerprint"
echo "Set Render PLAYER_RELEASE_CERT_SHA256 to this value and apply the environment change."
