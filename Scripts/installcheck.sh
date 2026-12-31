#!/bin/sh
# Compiles and runs a program and the example host against an installed RDLKit.
#   Scripts/installcheck.sh apple|gnustep <DESTDIR>
set -eu
platform=$1
destdir=$(cd "$2" && pwd)
root=$(cd "$(dirname "$0")/.." && pwd)
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
# Not from the source tree: gnustep-config's -I. would pick up the tree's headers.
cd "$out"

fail() { echo "installcheck: $*" >&2; exit 1; }

case "$platform" in
apple)
  flags=""
  for fw in RDLKit RDLKitUI; do
    xc="$destdir/$fw.xcframework"
    [ -d "$xc" ] || fail "no $fw.xcframework in $destdir"
    slice=$(ls -d "$xc"/macos-* 2>/dev/null | head -1)
    [ -n "$slice" ] || fail "$fw.xcframework has no macOS slice"
    archs=$(lipo -archs "$slice/$fw.framework/$fw")
    for arch in arm64 x86_64; do
      case " $archs " in *" $arch "*) ;; *) fail "$fw.framework is $archs, not arm64 and x86_64";; esac
    done
    [ -f "$slice/$fw.framework/Headers/$fw.h" ] || fail "$fw.framework has no $fw.h"
    flags="$flags -F$slice -Wl,-rpath,$slice"
  done
  headers="$(ls -d "$destdir"/RDLKit.xcframework/macos-*)/RDLKit.framework/Headers"
  for h in $(sed -n 's/^#import "\(.*\)"$/\1/p' "$headers/RDLKit.h"); do
    [ -f "$headers/$h" ] || fail "RDLKit.h imports $h, which RDLKit.framework does not have"
  done
  # shellcheck disable=SC2086
  clang -fobjc-arc $flags -framework RDLKit -framework AppKit \
    "$root/Scripts/installcheck/rdlkit-check.m" -o "$out/rdlkit-check"
  # shellcheck disable=SC2086
  clang -fobjc-arc $flags -framework RDLKitUI -framework RDLKit -framework AppKit \
    "$root/Examples/ReportHost/ReportHost.m" -o "$out/ReportHost"
  # Run as unpacked into .deps/, to prove rdlgen finds RDLKit.framework by its runpath alone.
  [ -x "$destdir/bin/rdlgen" ] || fail "no bin/rdlgen in $destdir"
  archs=$(lipo -archs "$destdir/bin/rdlgen")
  for arch in arm64 x86_64; do
    case " $archs " in *" $arch "*) ;; *) fail "bin/rdlgen is $archs, not arm64 and x86_64";; esac
  done
  mkdir "$out/deps"
  cp -R "$destdir"/RDLKit.xcframework "$destdir"/bin "$out/deps/"
  (cd "$root" && env -u DYLD_FRAMEWORK_PATH -u DYLD_LIBRARY_PATH Scripts/rdlgen-smoke.sh "$out/deps/bin/rdlgen")
  run=""
  ;;
gnustep)
  prefix=$destdir
  [ ! -d "$destdir/opt/gnustep" ] || prefix="$destdir/opt/gnustep"
  rdlkit_h=$(find "$prefix" -path '*/RDLKit/RDLKit.h' | head -1)
  kitui_h=$(find "$prefix" -path '*/RDLKitUI/RDLKitUI.h' | head -1)
  # libRDLKit.dll.a on Windows (the DLL itself is beside the tools).
  lib=$(find "$prefix" \( -name 'libRDLKit.so*' -o -name 'libRDLKit.dll.a' \) | head -1)
  uilib=$(find "$prefix" \( -name 'libRDLKitUI.so*' -o -name 'libRDLKitUI.dll.a' \) | head -1)
  [ -n "$rdlkit_h" ] || fail "no RDLKit/RDLKit.h under $destdir"
  [ -n "$kitui_h" ] || fail "no RDLKitUI/RDLKitUI.h under $destdir"
  [ -n "$lib" ] || fail "no libRDLKit under $destdir"
  [ -n "$uilib" ] || fail "no libRDLKitUI under $destdir"
  headers=$(dirname "$(dirname "$rdlkit_h")")
  libdir=$(dirname "$lib")
  for h in $(sed -n 's/^#import "\(.*\)"$/\1/p' "$headers/RDLKit/RDLKit.h"); do
    [ -f "$headers/RDLKit/$h" ] || fail "RDLKit.h imports $h, which make install did not install"
  done
  for h in $(sed -n 's/^#import "\(.*\)"$/\1/p' "$headers/RDLKitUI/RDLKitUI.h"); do
    [ -f "$headers/RDLKitUI/$h" ] || fail "RDLKitUI.h imports $h, which make install did not install"
  done
  xib=$(find "$prefix" -path '*/Libraries/RDLKitUI/Versions/*/Resources/RDLReportViewController.xib' | head -1)
  [ -n "$xib" ] || fail "RDLKitUI's XIBs are not in Libraries/RDLKitUI/Versions/*/Resources"
  cflags=$(gnustep-config --objc-flags)
  libs=$(gnustep-config --gui-libs)
  # shellcheck disable=SC2086
  clang $cflags -fobjc-arc -I"$headers" "$root/Scripts/installcheck/rdlkit-check.m" \
    -L"$libdir" -lRDLKit $libs -ldispatch -o "$out/rdlkit-check"
  # RDLKit names gnustep-gui itself, so it is loaded after it whatever order a
  # program links them in: else a library between the two that sends a message
  # as it is loaded crashes the program. Windows loads DLLs its own way.
  case "$lib" in
  *.so*)
    # shellcheck disable=SC2086
    clang $cflags -fobjc-arc -fPIC -shared "$root/Scripts/installcheck/loads-early.m" \
      $(gnustep-config --base-libs) -o "$out/libloads-early.so"
    # shellcheck disable=SC2086
    clang $cflags -fobjc-arc -I"$headers" "$root/Scripts/installcheck/rdlkit-check.m" \
      $libs -Wl,--no-as-needed -L"$out" -lloads-early -Wl,-rpath,"$out" -L"$libdir" -lRDLKit -ldispatch \
      -o "$out/rdlkit-check-gui-first"
    ;;
  esac
  # shellcheck disable=SC2086
  clang $cflags -fobjc-arc -I"$headers" "$root/Examples/ReportHost/ReportHost.m" \
    -L"$libdir" -lRDLKitUI -lRDLKit $libs -ldispatch -o "$out/ReportHost"
  export LD_LIBRARY_PATH="$libdir${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
  # Windows finds DLLs on PATH.
  dll=$(find "$prefix" -name 'RDLKit-*.dll' | head -1)
  [ -z "$dll" ] || PATH="$(dirname "$dll"):$PATH"
  # A staged install is not where GNUstep looks for the XIBs.
  if [ "$destdir" != "/" ]; then
    RDLKITUI_RESOURCES=$(dirname "$(dirname "$xib")")
    export RDLKITUI_RESOURCES
  fi
  run=""
  if [ -z "${DISPLAY:-}" ] && command -v xvfb-run > /dev/null; then run="xvfb-run -a"; fi
  ;;
*)
  fail "usage: $0 apple|gnustep <DESTDIR>"
  ;;
esac

$run "$out/rdlkit-check"
[ ! -x "$out/rdlkit-check-gui-first" ] || $run "$out/rdlkit-check-gui-first" \
  || fail "a program that names gnustep-gui before RDLKit does not run"
$run "$out/ReportHost" --self-test "$root/Examples/ReportHost/Stock.rdl"
echo "installcheck: $platform: RDLKit and RDLKitUI, as installed, compile and run"
