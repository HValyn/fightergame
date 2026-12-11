#!/usr/bin/env bash
# Create the Android RELEASE keystore, once. Run it yourself in a terminal: it asks for a password.
#
#   scripts/make_release_keystore.sh
#
# The key signs every Android build we publish. Google Play and Android only accept an update signed with the
# same key, so if this file or its password is lost, the game can never be updated. BACK IT UP in two places
# (e.g. a USB stick and a cloud drive) and keep the password in a password manager.
#
# The keystore lives outside the repo (never commit it): $NOKJHOK_KEYSTORE or ~/keys/nokjhok-release.keystore.
# scripts/build_all.sh --release signs with it and asks for the password (or reads $NOKJHOK_KEYSTORE_PASSWORD).
set -euo pipefail
KEYSTORE="${NOKJHOK_KEYSTORE:-$HOME/keys/nokjhok-release.keystore}"
ALIAS="nokjhok"

if [ -e "$KEYSTORE" ]; then
  echo "$KEYSTORE already exists. Not overwriting it: replacing a release key breaks updates." >&2
  exit 1
fi
mkdir -p "$(dirname "$KEYSTORE")"
chmod 700 "$(dirname "$KEYSTORE")"

read -rp "Name on the certificate (yours, or a studio name; players don't see it): " CN
[ -n "$CN" ] || { echo "a name is needed" >&2; exit 1; }
echo "keytool now asks for a keystore password twice (at least 6 characters). Write it down safely."

# PKCS12 keystores use one password for the store and the key, which is what Godot expects.
keytool -genkeypair -v -storetype PKCS12 -keystore "$KEYSTORE" -alias "$ALIAS" \
  -keyalg RSA -keysize 4096 -validity 10000 -dname "CN=$CN"
chmod 600 "$KEYSTORE"

echo
echo "Created $KEYSTORE (alias $ALIAS)."
echo "Now back it up in TWO places, then build with:  scripts/build_all.sh --release"
