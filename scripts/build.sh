#!/bin/sh
# Builds HydraNSI, 3Delight's Hydra render delegate (Apache-2.0), against
# the OpenUSD that Operandi's Hydra kit uses (Blender's library pack) and
# lays it out in kit/delight/usd-plugins, ready to package.
#
#   DELIGHT=/Applications/3Delight scripts/build.sh
#
# Needs:
#   DELIGHT         a 3Delight install (free download from 3delight.com):
#                   its nsi.h headers to compile against, and its oslc to
#                   compile HydraNSI's own OSL shaders. Nothing of
#                   3Delight's is copied into the kit, and no path to it is
#                   baked into the plug-in: Operandi loads the user's own
#                   3Delight before the plug-in. Default /Applications/3Delight
#                   on macOS.
#   OPERANDI_SRC    an Operandi checkout that has run scripts/build-cycles.sh
#                   (Blender's library pack, development/cycles/src/lib/<platform>);
#                   default ../Operandi. Or OPERANDI_LIBRARY_PACK=<folder>.
#   HYDRANSI_COMMIT HydraNSI's commit; default the one below, which builds
#                   against OpenUSD 26.08 (HydraNSI has no recent tags).
#
# macOS (Apple silicon) is tested. Linux uses the same steps (not yet
# tried); Windows needs its own (not written yet).
set -eu
cd "$(dirname "$0")/.."
HERE="$PWD"

case "$(uname)" in
    Darwin) LIB3DELIGHT=lib/lib3delight.dylib; SHARED=dylib; PLATFORM=macos_$(uname -m | sed 's/x86_64/x64/')
            DELIGHT="${DELIGHT:-/Applications/3Delight}" ;;
    Linux) LIB3DELIGHT=lib/lib3delight.so; SHARED=so; PLATFORM=linux_x64; DELIGHT="${DELIGHT:-}" ;;
    *) echo "build.sh: macOS and Linux only for now"; exit 1 ;;
esac
[ -n "$DELIGHT" ] && [ -f "$DELIGHT/$LIB3DELIGHT" ] && [ -f "$DELIGHT/include/nsi.h" ] && [ -x "$DELIGHT/bin/oslc" ] || {
    echo "Set DELIGHT to the 3Delight install (the folder with $LIB3DELIGHT, include/nsi.h and bin/oslc)."
    echo "It's a free download from 3delight.com."
    exit 1
}
DELIGHT="$(cd "$DELIGHT" && pwd)"
export DELIGHT
DELIGHT_VERSION="$("$DELIGHT/bin/renderdl" -v 2>&1 | awk 'NR==1{print $3}')"
HYDRANSI_COMMIT="${HYDRANSI_COMMIT:-26722ebe3fb8246a2d97b193e73afbc3b6531e67}"
echo "3Delight $DELIGHT_VERSION, HydraNSI $HYDRANSI_COMMIT"

PACK="${OPERANDI_LIBRARY_PACK:-}"
if [ -z "$PACK" ]; then
    SRC_ROOT="${OPERANDI_SRC:-$HERE/../Operandi}"
    PACK="$SRC_ROOT/development/cycles/src/lib/$PLATFORM"
    # A worktree uses its main checkout's download.
    if [ ! -d "$PACK/usd" ] && MAIN="$(git -C "$SRC_ROOT" rev-parse --git-common-dir 2>/dev/null)"; then
        PACK="$(cd "$SRC_ROOT" && cd "$MAIN/.." && pwd)/development/cycles/src/lib/$PLATFORM"
    fi
fi
[ -d "$PACK/usd" ] || {
    echo "Blender's library pack wasn't found at $PACK:"
    echo "run scripts/build-cycles.sh in Operandi, or set OPERANDI_SRC / OPERANDI_LIBRARY_PACK"
    exit 1
}
PACK="$(cd "$PACK" && pwd)"

SRC=build/HydraNSI/src
BUILD=build/HydraNSI/build
INSTALL="$HERE/build/HydraNSI/install"
if [ "$(git -C "$SRC" rev-parse HEAD 2>/dev/null || true)" != "$HYDRANSI_COMMIT" ]; then
    rm -rf "$SRC" "$BUILD"
    git clone -q https://gitlab.com/3Delight/HydraNSI.git "$SRC"
    git -C "$SRC" -c advice.detachedHead=false checkout -q "$HYDRANSI_COMMIT"
    # Our source patches, in order (patches/README.md says why each).
    for p in patches/*.patch; do
        [ -f "$p" ] && git -C "$SRC" apply "$HERE/$p"
    done
fi

# The pack's OpenUSD has no CMake config: cmake/pxrConfig.cmake stands in
# for it. OpenUSD's headers refer to Python; the plug-in leaves those
# symbols to the program that loads it (the Hydra helper carries the
# pack's Python), hence dynamic_lookup on macOS. The plug-in reaches
# 3Delight only through NSI's run-time lookup (nsi_dynamic.hpp), so it
# doesn't link lib3delight. HydraNSI already gives depth normalised to
# [0, 1] as Storm does, so Operandi's live view can put its grid and
# handles behind 3Delight's surfaces. Source paths in its messages are
# made relative, so no folder of the build machine is left in it.
LINKER_FLAGS=""
[ "$(uname)" = Darwin ] && LINKER_FLAGS="-undefined dynamic_lookup"
cmake -S "$SRC" -B "$BUILD" -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -Dpxr_DIR="$HERE/cmake" -DLIBRARY_PACK="$PACK" \
    -D3Delight_ROOT_DIR="$DELIGHT" \
    -DCMAKE_CXX_FLAGS="-Wno-deprecated-declarations -Wno-inconsistent-missing-override -ffile-prefix-map=$HERE/= -ffile-prefix-map=$PACK/=" \
    -DCMAKE_SKIP_RPATH=ON \
    -DCMAKE_SHARED_LINKER_FLAGS="$LINKER_FLAGS" \
    -DCMAKE_INSTALL_PREFIX="$INSTALL"
cmake --build "$BUILD"
rm -rf "$INSTALL"
cmake --install "$BUILD" >/dev/null

# No search path may point at this machine (3Delight, the pack): Operandi's
# helper supplies OpenUSD and TBB, and loads the user's 3Delight first.
OUT=kit/delight/usd-plugins
rm -rf "$OUT"
mkdir -p "$OUT"
cp -R "$INSTALL/." "$OUT/"
printf '{\n    "Includes": [ "*/resources/" ]\n}\n' > "$OUT/plugInfo.json"
for lib in "$OUT"/*/*."$SHARED"; do
    if [ "$(uname)" = Darwin ]; then
        for rpath in $(otool -l "$lib" | awk '/LC_RPATH/{getline; getline; print $2}'); do
            install_name_tool -delete_rpath "$rpath" "$lib"
        done
        codesign --force --sign - "$lib" 2>/dev/null || true
    elif command -v patchelf >/dev/null; then
        patchelf --remove-rpath "$lib"
    fi
done
cp "$SRC/LICENSE" "$OUT/HydraNSI-LICENSE.txt"
echo "Built the 3Delight kit's plug-ins into $HERE/$OUT (for 3Delight ${DELIGHT_VERSION%.*})"
