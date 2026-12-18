#!/usr/bin/env bash
set -euo pipefail

if [[ ! -t 0 ]]; then
  echo "Run this script in an interactive terminal so keytool can prompt for passwords." >&2
  exit 1
fi

repo_root="$(cd "$(dirname "$0")/.." && pwd -P)"
keystore_path="${1:-$HOME/.config/orion-player/release/orion-player-prod.p12}"
if [[ "$keystore_path" != /* ]]; then
  echo "Pass an absolute keystore path outside the repository." >&2
  exit 1
fi

umask 077
mkdir -p "$(dirname "$keystore_path")"
keystore_dir="$(cd "$(dirname "$keystore_path")" && pwd -P)"
keystore_path="$keystore_dir/$(basename "$keystore_path")"
if [[ "$keystore_path" == "$repo_root"/* ]]; then
  echo "The production keystore must be outside the repository." >&2
  exit 1
fi
if [[ -e "$keystore_path" ]]; then
  echo "Refusing to replace an existing keystore: $keystore_path" >&2
  exit 1
fi

echo "Creating $keystore_path"
echo "keytool will prompt for the keystore password. Use the same password for the key if prompted."
keytool -genkeypair \
  -keystore "$keystore_path" \
  -storetype PKCS12 \
  -alias orion-player-prod \
  -keyalg RSA -keysize 4096 -sigalg SHA256withRSA \
  -validity 10950 \
  -dname "CN=Orion Player, O=Orion"
chmod 600 "$keystore_path"
echo "Keystore created. Back it up securely before the first release."
echo "To display its certificate SHA-256, run: keytool -list -v -keystore '$keystore_path' -alias orion-player-prod"
