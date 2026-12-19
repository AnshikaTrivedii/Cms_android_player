#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd -P)"
cd "$repo_root"

sdk_root="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
if [[ -z "$sdk_root" ]]; then
  echo "Set ANDROID_HOME or ANDROID_SDK_ROOT to the Android SDK." >&2
  exit 1
fi
build_tools="${ORION_BUILD_TOOLS_VERSION:-35.0.0}"
apksigner="$sdk_root/build-tools/$build_tools/apksigner"
aapt="$sdk_root/build-tools/$build_tools/aapt"
for tool in "$apksigner" "$aapt"; do
  if [[ ! -x "$tool" ]]; then
    echo "Required Android SDK tool is missing: $tool" >&2
    exit 1
  fi
done

./gradlew --no-daemon :app:assembleRelease
apk="$repo_root/app/build/outputs/apk/release/app-release.apk"
if [[ ! -f "$apk" ]]; then
  echo "Gradle did not produce $apk" >&2
  exit 1
fi

certs="$("$apksigner" verify --print-certs "$apk")"
printf '%s\n' "$certs"
signer_count="$(printf '%s\n' "$certs" | grep -Ec '^Signer #[0-9]+ certificate SHA-256 digest: ' || true)"
if [[ "$signer_count" != 1 ]]; then
  echo "Expected exactly one APK signer; found $signer_count." >&2
  exit 1
fi
fingerprint="$(printf '%s\n' "$certs" | sed -n 's/^Signer #1 certificate SHA-256 digest: //p')"
fingerprint="$(printf '%s' "$fingerprint" | tr -d ':[:space:]' | tr '[:upper:]' '[:lower:]')"
if [[ ! "$fingerprint" =~ ^[0-9a-f]{64}$ ]]; then
  echo "Could not read a SHA-256 certificate fingerprint from apksigner." >&2
  exit 1
fi
if [[ -n "${ORION_RELEASE_CERT_SHA256:-}" ]]; then
  expected="$(printf '%s' "$ORION_RELEASE_CERT_SHA256" | tr -d ':[:space:]' | tr '[:upper:]' '[:lower:]')"
  if [[ "$fingerprint" != "$expected" ]]; then
    echo "APK signer fingerprint differs from ORION_RELEASE_CERT_SHA256." >&2
    exit 1
  fi
fi

package_line="$("$aapt" dump badging "$apk" | grep -m1 '^package: ' || true)"
if [[ "$package_line" =~ name=\'([^\']+)\' ]]; then
  package_name="${BASH_REMATCH[1]}"
else
  echo "Could not read the APK package name." >&2
  exit 1
fi
if [[ "$package_line" =~ versionCode=\'([0-9]+)\' ]]; then
  version_code="${BASH_REMATCH[1]}"
else
  echo "Could not read the APK versionCode." >&2
  exit 1
fi
if [[ "$package_name" != "com.orion.player" ]]; then
  echo "Unexpected package name: $package_name" >&2
  exit 1
fi

latest_code=0
while IFS= read -r tag; do
  if [[ "$tag" =~ ^player-v([0-9]+)$ ]] && (( 10#${BASH_REMATCH[1]} > latest_code )); then
    latest_code=$((10#${BASH_REMATCH[1]}))
  fi
done < <(git tag --list 'player-v*')
if (( 10#$version_code <= latest_code )); then
  echo "APK versionCode $version_code must exceed the latest production tag player-v$latest_code." >&2
  exit 1
fi

size_bytes="$(wc -c < "$apk" | tr -d '[:space:]')"
if (( size_bytes >= 200000000 )); then
  echo "APK is $size_bytes bytes, at or above the 200 MB limit." >&2
  exit 1
fi

echo "Verified APK: $apk"
echo "Package: $package_name"
echo "versionCode: $version_code (previous production: $latest_code)"
echo "Size: $size_bytes bytes (< 200 MB)"
echo "Signers: $signer_count"
echo "Certificate SHA-256: $fingerprint"
