#!/bin/sh
# Builds and packages the 3Delight kit for this machine's platform, and
# prints the command that uploads it to the kit's GitHub release.
#
#   DELIGHT=/Applications/3Delight scripts/release.sh
#
# The downloads are built on our own machines (the Mac, the Linux box and
# the Windows PC) because the build needs a 3Delight install (its
# headers and OSL compiler), which can't be put on GitHub's cloud
# machines. Run this once per platform; each run adds its package to
# dist/ and its line to dist/SHA256SUMS.txt, then upload them by hand
# with the printed command. Nothing is uploaded here.
#
# Writes dist/delight-<version>-<os>-<arch>.opkit with Operandi's
# scripts/package-kit.sh (OPERANDI_SRC, default ../Operandi), the name
# Operandi's Get <kit>… looks for.
set -eu
cd "$(dirname "$0")/.."
HERE="$PWD"
SRC_ROOT="${OPERANDI_SRC:-$HERE/../Operandi}"
[ -x "$SRC_ROOT/scripts/package-kit.sh" ] || {
    echo "Operandi's scripts/package-kit.sh wasn't found: set OPERANDI_SRC to an Operandi checkout"
    exit 1
}

OPERANDI_SRC="$SRC_ROOT" scripts/build.sh

VERSION=$(sed -n 's/^version *= *"\(.*\)"/\1/p' kit/delight/kit.toml | head -n 1)
mkdir -p dist
if command -v zip >/dev/null 2>&1; then
    "$SRC_ROOT/scripts/package-kit.sh" kit/delight "$HERE/dist"
else
    # Git Bash on Windows has no zip: the same package (the kit folder at
    # the top, no dot files; this kit has no bin/) made with the first
    # Python that runs (Windows' python3 may be the Microsoft Store's
    # stand-in, which only prints a hint).
    PY=""
    for p in python3 python py; do
        if command -v "$p" >/dev/null 2>&1 && "$p" -c '' >/dev/null 2>&1; then PY="$p"; break; fi
    done
    [ -n "$PY" ] || { echo "release.sh needs zip or Python to pack the kit"; exit 1; }
    os=$(uname -s); arch=$(uname -m)
    case "$os" in Darwin) os=macos ;; Linux) os=linux ;; *) os=windows ;; esac
    case "$arch" in arm64) arch=aarch64 ;; amd64) arch=x86_64 ;; esac
    "$PY" -c '
import os, sys, zipfile
kit, out = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for root, dirs, files in os.walk(kit):
        dirs[:] = sorted(d for d in dirs if not d.startswith("."))
        for f in sorted(files):
            if not f.startswith("."):
                path = os.path.join(root, f)
                z.write(path, os.path.relpath(path, kit).replace(os.sep, "/"))
' kit/delight "dist/delight-$VERSION-$os-$arch.opkit"
    echo "Packed dist/delight-$VERSION-$os-$arch.opkit"
fi

# One line per package, the other platforms' lines kept.
cd dist
: > SHA256SUMS.new
for f in delight-"$VERSION"-*.opkit; do
    # Git Bash's tools mark binary files with '*': same lines everywhere.
    if command -v shasum >/dev/null 2>&1; then
        [ -f "$f" ] && shasum -a 256 "$f" | sed 's/ \*/  /' >> SHA256SUMS.new
    else
        [ -f "$f" ] && sha256sum "$f" | sed 's/ \*/  /' >> SHA256SUMS.new
    fi
done
mv SHA256SUMS.new SHA256SUMS.txt
cat SHA256SUMS.txt
cd ..

TAG="v$VERSION"
echo
echo "Packages are in $HERE/dist. To publish them (the release needs making once):"
echo "  gh release create $TAG --repo operandi3d/operandi-kit-3delight --title \"3Delight kit $VERSION\" --notes \"Needs 3Delight 2.9 (free from 3delight.com), installed separately.\""
echo "  gh release upload $TAG --repo operandi3d/operandi-kit-3delight --clobber dist/delight-$VERSION-*.opkit dist/SHA256SUMS.txt"
