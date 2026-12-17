#!/usr/bin/env bash
# Packs the program and the phone app into dist/. Build the app first, as
# README.md says. Arguments go to build.sh.
set -euo pipefail
cd "$(dirname "$0")"
version=$(tr -d '\r\n' <android/app/src/main/assets/version)
number() { sed -n "s/.*<$1 Value=\"\([0-9]*\)\".*/\1/p" agneta.lpi; }
project="$(number MajorVersionNr | grep . || echo 0).$(number MinorVersionNr | grep . || echo 0).$(number RevisionNr | grep . || echo 0)"
if [ "$version" != "$project" ]; then
  echo "The phone app is $version, but agneta.lpi says $project." >&2
  exit 1
fi
if [ "$(head -n 1 android/app/src/main/assets/whatsnew | tr -d '\r')" != "$version" ]; then
  echo "android/app/src/main/assets/whatsnew is not about $version yet." >&2
  exit 1
fi
app=android/app/build/outputs/apk/release/app-release.apk
if [ ! -f "$app" ] || [ "$(unzip -p "$app" assets/version)" != "$version" ]; then
  echo "The phone app $version is not built yet." >&2
  exit 1
fi
./build.sh "$@"
# the program has to carry this very app, not one from an earlier build
if ! python3 -I -c 'import sys; a=open(sys.argv[1],"rb").read(); sys.exit(0 if a in open(sys.argv[2],"rb").read() else 1)' "$app" bin/agneta; then
  echo "bin/agneta does not carry the phone app $version that was built." >&2
  exit 1
fi
stage=$(mktemp -d)
trap 'rm -rf "${stage:?}"' EXIT
name="agneta-$version-linux-x86_64"
mkdir -p dist "$stage/$name"
cp bin/agneta bin/agneta.apk README.md LICENSE "$stage/$name/"
strip --strip-all "$stage/$name/agneta"
tar --sort=name --mtime="@${SOURCE_DATE_EPOCH:-0}" --owner=0 --group=0 --numeric-owner -czf "dist/$name.tar.gz" -C "$stage" "$name"
(cd dist && sha256sum "$name.tar.gz" >"$name.tar.gz.sha256")
echo "Built dist/$name.tar.gz"
