#!/bin/sh
# Builds bin/agneta with lazbuild.  Set LAZARUS_DIR to a Lazarus source tree,
# or have lazbuild on the PATH.  The packages it needs are listed in
# README.md and must be known to that Lazarus.
# Usage: ./build.sh [--ws=gtk2] [extra lazbuild arguments]
set -eu
cd "$(dirname "$0")"
mkdir -p bin
LAZBUILD=lazbuild
[ -z "${LAZARUS_DIR:-}" ] || LAZBUILD="$LAZARUS_DIR/lazbuild"
WS=--ws=gtk3
case "$(uname -s)" in
  Darwin) WS=--ws=cocoa ;;
  MINGW*|MSYS*|CYGWIN*) WS=--ws=win32 ;;
esac
for a in "$@"; do
  case "$a" in
    --ws=*) WS="$a"; shift ;;
  esac
done

# The phone app travels inside the program, when there is one.
APK=android/app/build/outputs/apk/release/app-release.apk
FPCRES="${FPCRES:-fpcres}"
if [ -f "$APK" ] && command -v "$FPCRES" >/dev/null; then
  echo "PHONE_APP RCDATA \"$PWD/$APK\"" > src/phoneapp.rc
  "$FPCRES" -of res -o src/phoneapp.res src/phoneapp.rc
  # lazbuild takes the new resource only when the unit that names it compiles
  touch src/frmphoneappu.pas
  set -- "$@" --opt=-dPHONE_APP
fi
"$LAZBUILD" $WS "$@" agneta.lpi

# Beside it as well, for a build without fpcres.
if [ -f "$APK" ]; then cp "$APK" bin/agneta.apk; fi

# Installs the new build on this machine when a local install step is set up.
if [ -x tools/install-local.sh ]; then tools/install-local.sh; fi
