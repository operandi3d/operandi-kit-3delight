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
#                   on macOS, the newest /opt/3delight-*/Linux-x86_64 or
#                   ~/software/3delight-*/Linux-x86_64 on Linux and
#                   C:/Program Files/3Delight on Windows.
#   OPERANDI_SRC    an Operandi checkout that has run scripts/build-cycles.sh
#                   (Blender's library pack, development/cycles/src/lib/<platform>);
#                   default ../Operandi. Or OPERANDI_LIBRARY_PACK=<folder>.
#   HYDRANSI_COMMIT HydraNSI's commit; default the one below, which builds
#                   against OpenUSD 26.08 (HydraNSI has no recent tags).
#
# Runs on macOS, Linux (x86_64) and Windows (x64, from Git Bash, with
# Visual Studio's C++ build tools, like Operandi's own Windows build).
set -eu
cd "$(dirname "$0")/.."
HERE="$PWD"
# Git Bash on Windows: CMake needs C:/... paths, not /c/...
native() { if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else echo "$1"; fi; }
EXE=""

case "$(uname)" in
    Darwin) LIB3DELIGHT=lib/lib3delight.dylib; SHARED=dylib; PLATFORM=macos_$(uname -m | sed 's/x86_64/x64/')
            DELIGHT="${DELIGHT:-/Applications/3Delight}" ;;
    Linux) LIB3DELIGHT=lib/lib3delight.so; SHARED=so; PLATFORM=linux_x64
           # 3Delight's install script makes <prefix>/3delight-<version>/Linux-x86_64.
           DELIGHT="${DELIGHT:-$(ls -d /opt/3delight-*/Linux-x86_64 "$HOME"/software/3delight-*/Linux-x86_64 2>/dev/null | sort -V | tail -n 1)}" ;;
    MINGW* | MSYS* | CYGWIN*)
        LIB3DELIGHT=bin/3Delight.dll; SHARED=dll; PLATFORM=windows_x64; EXE=.exe
        DELIGHT="${DELIGHT:-/c/Program Files/3Delight}"
        if ! command -v cmake >/dev/null 2>&1; then
            # Visual Studio Build Tools ship CMake but don't put it on the PATH.
            VSWHERE="/c/Program Files (x86)/Microsoft Visual Studio/Installer/vswhere.exe"
            if [ -x "$VSWHERE" ]; then
                VS="$(cygpath -u "$("$VSWHERE" -latest -products '*' -property installationPath | tr -d '\r')")"
                PATH="$VS/Common7/IDE/CommonExtensions/Microsoft/CMake/CMake/bin:$VS/Common7/IDE/CommonExtensions/Microsoft/CMake/Ninja:$PATH"
            fi
        fi
        ;;
    *) echo "build.sh: macOS, Linux or Windows (Git Bash)"; exit 1 ;;
esac
[ -n "$DELIGHT" ] && [ -f "$DELIGHT/$LIB3DELIGHT" ] && [ -f "$DELIGHT/include/nsi.h" ] && [ -x "$DELIGHT/bin/oslc$EXE" ] || {
    echo "Set DELIGHT to the 3Delight install (the folder with $LIB3DELIGHT, include/nsi.h and bin/oslc$EXE)."
    echo "It's a free download from 3delight.com."
    exit 1
}
DELIGHT="$(cd "$DELIGHT" && pwd)"
export DELIGHT
DELIGHT_VERSION="$(LD_LIBRARY_PATH="$DELIGHT/lib" PATH="$DELIGHT/bin:$PATH" "$DELIGHT/bin/renderdl$EXE" -v 2>&1 | tr -d '\r' | awk 'NR==1{print $3}')"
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
# On Windows the plug-in links Python's and oneTBB's import libraries
# instead (their headers ask for them by name), and the DLLs come from the
# Hydra helper's folder.
LINKER_FLAGS=""
CXX_FLAGS="-Wno-deprecated-declarations -Wno-inconsistent-missing-override -ffile-prefix-map=$HERE/= -ffile-prefix-map=$PACK/="
GENERATOR="-G Ninja"
if [ "$(uname)" = Darwin ]; then
    LINKER_FLAGS="-undefined dynamic_lookup"
elif [ "$SHARED" = dll ]; then
    PYTHON_LIBS="$(ls -d "$PACK"/python/3*/libs | head -n 1)"
    LINKER_FLAGS="/LIBPATH:$(native "$PYTHON_LIBS") /LIBPATH:$(native "$PACK/tbb/lib")"
    # MSVC: C++ exceptions on, no warnings about OpenUSD's own headers,
    # and /pathmap in place of -ffile-prefix-map.
    CXX_FLAGS="/EHsc /wd4244 /wd4267 /wd4305 /wd4996 /experimental:deterministic /pathmap:$(native "$HERE")=. /pathmap:$(native "$PACK")=."
    # Ninja finds the Windows compiler only inside a Visual Studio
    # developer prompt; otherwise CMake's Visual Studio generator finds it.
    [ -z "${VCINSTALLDIR:-}" ] && GENERATOR=""
fi
cmake -S "$(native "$SRC")" -B "$(native "$BUILD")" $GENERATOR -DCMAKE_BUILD_TYPE=Release \
    -Dpxr_DIR="$(native "$HERE/cmake")" -DLIBRARY_PACK="$(native "$PACK")" \
    -D3Delight_ROOT_DIR="$(native "$DELIGHT")" \
    -DCMAKE_CXX_FLAGS="$CXX_FLAGS" \
    -DCMAKE_SKIP_RPATH=ON \
    -DCMAKE_SHARED_LINKER_FLAGS="$LINKER_FLAGS" \
    -DCMAKE_INSTALL_PREFIX="$(native "$INSTALL")"
cmake --build "$BUILD" --config Release
rm -rf "$INSTALL"
cmake --install "$BUILD" --config Release >/dev/null

# No search path may point at this machine (3Delight, the pack): Operandi's
# helper supplies OpenUSD and TBB, and loads the user's 3Delight first.
OUT=kit/delight/usd-plugins
rm -rf "$OUT"
mkdir -p "$OUT"
cp -R "$INSTALL/." "$OUT/"
printf '{\n    "Includes": [ "*/resources/" ]\n}\n' > "$OUT/plugInfo.json"
# Windows' install adds the plug-ins' import libraries: nothing links them.
[ "$SHARED" = dll ] && find "$OUT" -name '*.lib' -delete
for lib in "$OUT"/*/*."$SHARED"; do
    if [ "$(uname)" = Darwin ]; then
        for rpath in $(otool -l "$lib" | awk '/LC_RPATH/{getline; getline; print $2}'); do
            install_name_tool -delete_rpath "$rpath" "$lib"
        done
        codesign --force --sign - "$lib" 2>/dev/null || true
    elif [ "$(uname)" = Linux ]; then
        command -v patchelf >/dev/null || { echo "build.sh needs patchelf (sudo apt install patchelf)"; exit 1; }
        patchelf --remove-rpath "$lib"
        # The helper loads the user's lib3delight.so first, by its full
        # path; a NEEDED entry for it could pull in a second copy (or fail
        # to load). HydraNSI looks NSI up at run time, so it needs none.
        patchelf --remove-needed lib3delight.so "$lib"
    fi
done
cp "$SRC/LICENSE" "$OUT/HydraNSI-LICENSE.txt"
echo "Built the 3Delight kit's plug-ins into $HERE/$OUT (for 3Delight ${DELIGHT_VERSION%.*})"
