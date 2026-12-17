#!/usr/bin/env bash
# Makes the key every release of the phone app is signed with. Android takes
# an update only when it is signed with the same key, so keep copies of the
# folder somewhere safe, away from the computer too.
# The key lives outside the project, so that no copy of the project takes it
# along: give the folder as AGNETA_SIGNING_DIR. The build finds it through
# AGNETA_SIGNING, the signing.properties in that folder.
set -euo pipefail
dir="${AGNETA_SIGNING_DIR:?the folder for the key, outside the project}"
case "$(realpath -m "$dir")/" in
  "$(realpath "$(dirname "$0")/..")"/*) echo "The key has to be outside the project." >&2; exit 1 ;;
esac

if [ -e "$dir/agneta-release.p12" ] || [ -e "$dir/signing.properties" ]; then
  echo "There is a key there already; it stays as it is."
  exit 1
fi

umask 077
mkdir -p "$dir"
password="$(openssl rand -hex 32)"
keytool -genkeypair -noprompt \
  -keystore "$dir/agneta-release.p12" -storetype PKCS12 \
  -storepass "$password" -keypass "$password" \
  -alias agneta -keyalg RSA -keysize 4096 -validity 10000 \
  -dname "CN=Agneta"

{
  echo 'storeFile=agneta-release.p12'
  echo "storePassword=$password"
  echo 'keyAlias=agneta'
  echo "keyPassword=$password"
} > "$dir/signing.properties"

echo "Made. Build with AGNETA_SIGNING=$dir/signing.properties, and keep copies of $dir."
