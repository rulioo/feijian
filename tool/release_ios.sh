#!/usr/bin/env bash
#
# Builds the iOS release and puts the .ipa where it can be handed over.
#
# This one only runs on macOS. Not a limitation of the script: an iOS app can be
# built only by Xcode, and Xcode only runs on macOS — there is no cross-compiler
# and no way to produce even an unsigned .app from Windows, because the build
# needs Apple's SDK, clang and `codesign`. Everywhere else the script says so and
# stops, rather than bumping the version and then failing to build.
#
# The version rule is tool/bump_version.sh's, shared with the Windows and Android
# scripts: every build moves the last component and the `+N`, so a build has a
# name of its own. That matters more on iOS than anywhere else — App Store
# Connect refuses an upload whose build number it has already seen for that
# version, so a rebuild that reused the number would be rejected server-side,
# after the whole build.
#
# The .ipa is copied into ios/ under the name the other artifacts use
# (`feijian-<version>-ios.ipa`), because that is the folder people look in for
# it. ios/.gitignore keeps it out of the repository: it is output, like /dist/
# and /install/.
#
# Signing is not done here. `flutter build ipa` uses the team selected in
# ios/Runner.xcworkspace — Xcode › Runner target › Signing & Capabilities — and
# refuses to produce a .ipa without one. Choosing the distribution method is the
# one thing this script takes:
#
#   tool/release_ios.sh                       # default: Xcode picks
#   tool/release_ios.sh --export-method ad-hoc
#   tool/release_ios.sh --export-method app-store
#
# This does not run the tests. Run `flutter test` first, or the artifact is a
# build of code nobody checked.
#
# Usage:  tool/release_ios.sh [--export-method app-store|ad-hoc|development]
#
set -euo pipefail

if [ "$(uname -s)" != "Darwin" ]; then
  echo "this builds an iOS app, which needs macOS and Xcode. Nothing was changed and nothing was built." >&2
  exit 1
fi

cd "$(dirname "$0")/.."
. tool/bump_version.sh

# The export method, if one was asked for. Passed to Flutter untouched otherwise,
# so a project with its own export options plist keeps working.
export_args=()
while [ $# -gt 0 ]; do
  case "$1" in
    --export-method)
      [ $# -ge 2 ] || { echo "--export-method needs a value" >&2; exit 1; }
      export_args+=("$1" "$2")
      shift 2
      ;;
    *)
      echo "unknown argument: $1" >&2
      exit 1
      ;;
  esac
done

trap bump_restore ERR

bump_version pubspec.yaml lib/core/constants.dart

# `flutter build ipa` archives and exports in one step. It also regenerates the
# Dart AOT half; unlike the Windows script this does not delete
# .dart_tool/flutter_build first — the stale-snapshot failure recorded there was
# measured on the Windows CMake pipeline, and a Mac build is not the same
# pipeline. If a version constant ever comes out wrong in an .ipa, that is where
# to look first.
flutter build ipa --release "${export_args[@]}"

# Past this point the version is real and should stay.
trap - ERR

# The compiler puts the .ipa under build/ios/ipa/. It is allowed to be more than
# one file (an app with several export methods can leave several), so the newest
# is taken rather than assuming a name.
ipa=$(ls -t build/ios/ipa/*.ipa 2>/dev/null | head -n 1 || true)
if [ -z "$ipa" ]; then
  echo "flutter build ipa reported success and there is no .ipa in build/ios/ipa. Was a signing team selected in ios/Runner.xcworkspace?" >&2
  exit 1
fi

out="ios/feijian-$BUMP_NEW-ios.ipa"
mkdir -p ios
cp "$ipa" "$out"

echo "$out  ($(wc -c < "$out") bytes)"
echo
echo "install:  Xcode › Window › Devices and Simulators, drag the .ipa onto the"
echo "          device; or upload it to App Store Connect / TestFlight."
echo "details:  ios/readme.md"
