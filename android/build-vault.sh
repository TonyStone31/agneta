#!/usr/bin/env bash
# Builds the vault code for the phone into app/src/main/jniLibs. It needs a
# Free Pascal for aarch64-android and the sources of three libraries:
#   FPC_ANDROID   folder with bin/ppcrossa64 and lib/fpc/<version>/fpc.cfg
#   ANDROID_TOOLS folder with the binary tools (aarch64-linux-android-ld ...)
#   CRYPTOLIB, HASHLIB, SIMPLEBASELIB   the src folders of CryptoLib4Pascal,
#                 HashLib4Pascal and SimpleBaseLib4Pascal
set -euo pipefail
cd "$(dirname "$0")"
: "${FPC_ANDROID:?}" "${ANDROID_TOOLS:?}" "${ANDROID_LIBS:?folder with libc.so and libdl.so}"
: "${CRYPTOLIB:?}" "${HASHLIB:?}" "${SIMPLEBASELIB:?}"
out=app/src/main/jniLibs/arm64-v8a
mkdir -p "$out" vault/lib
options=()
while IFS= read -r folder; do
  options+=("-Fu$folder" "-Fi$folder")
done < <(find "$CRYPTOLIB" "$HASHLIB" "$SIMPLEBASELIB" -type d -not -path '*/Packages*' -not -path '*/lib/*')
config=("$FPC_ANDROID"/lib/fpc/*/fpc.cfg)
# pages of 16 KB, which newer phones have
"$FPC_ANDROID/bin/ppcrossa64" -n "@${config[0]}" -Tandroid -Paarch64 -O2 -Xs -XX -CX -vew \
  "-FD$ANDROID_TOOLS" -XPaarch64-linux-android- "-Fl$ANDROID_LIBS" -k-zmax-page-size=16384 \
  -Fu../src -Fuvault "${options[@]}" -FUvault/lib "-o$out/libagnetavault.so" vault/agnetavault.lpr
