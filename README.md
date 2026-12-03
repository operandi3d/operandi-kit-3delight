# 3Delight kit for Operandi

Adds **3Delight** to the renderers of [Operandi](https://github.com/operandi3d/operandi)'s
bundled Hydra kit. With this kit on, the Render item's Renderer choice
offers **3Delight (Hydra)** for final renders (F9).

The kit carries only [HydraNSI](https://gitlab.com/3Delight/HydraNSI),
3Delight's Hydra render delegate (open source, Apache-2.0), and the OSL
shaders HydraNSI ships as source, compiled. **3Delight itself is not
included**: it is closed source. It is a separate download from its maker,
[3delight.com](https://www.3delight.com): the free licence renders on up
to 12 cores and allows commercial use. Operandi finds it and loads it.

## Using it

1. Install 3Delight from [3delight.com](https://www.3delight.com) (3Delight
   2.9 matches this kit).
2. Install the kit: download `delight-<version>-<your platform>.opkit`
   from this repository's Releases and open it in Operandi, then turn it
   on.
3. Check **Preferences > Rendering > Renderer Libraries > 3Delight
   Folder**. Operandi looks in the usual install places
   (`/Applications/3Delight` on macOS, `/opt/3delight-<version>/Linux-x86_64`
   or `~/software/3delight-<version>/Linux-x86_64` on Linux,
   `C:\Program Files\3Delight` on Windows); choose the folder yourself if
   3Delight is somewhere else (the folder with `lib/lib3delight.dylib`,
   `lib/lib3delight.so` or `bin\3Delight.dll`).

Needs Operandi with kit API 3 and `[hydra]` plug-in support (from
December 2026).

## Building

The packages are built on our own machines, one per platform, because the
build needs 3Delight installed: its `nsi.h` headers to compile against and
its `oslc` to compile HydraNSI's shaders. Nothing of 3Delight's is copied
into the kit, and the plug-in has no path to it baked in (HydraNSI reaches
3Delight through NSI's run-time lookup).

```sh
DELIGHT=/Applications/3Delight scripts/release.sh
```

`scripts/build.sh` fetches HydraNSI (commit `26722ebe`, 2026-11-04; its
last tag is from 2018), builds only its render delegate against the
OpenUSD of Operandi's Hydra kit (Blender's library pack, from an Operandi
checkout that has run `scripts/build-cycles.sh`; set `OPERANDI_SRC` if it
isn't `../Operandi`) and lays out `kit/delight/usd-plugins`. The pack
has no OpenUSD CMake config, so `cmake/pxrConfig.cmake` stands in for one.
Source patches, if any, go in `patches/` (none are needed now).
`scripts/release.sh` runs the build, packages
`dist/delight-<version>-<os>-<arch>.opkit` with Operandi's
`scripts/package-kit.sh`, writes `dist/SHA256SUMS.txt` and prints the
`gh release` commands to upload them.

`operandi-tests/kit_renderer_3delight_tests.rs` is the Operandi-side test
(an F9 render of a red, lit cube through the Hydra helper), kept here
until it moves into Operandi's `crates/operandi-cycles/src`. It passes
once Operandi's Hydra helper says which MaterialX its OpenPBR materials
use (`operandi-tests/hydra-helper-mtlx-version.patch`): without that,
HydraNSI assumes MaterialX 1.38, which has no OpenPBR, and surfaces
render black.

Built and tested on macOS (Apple silicon), Linux (x86_64, needs
`patchelf`) and Windows (x64, from Git Bash with Visual Studio's C++
build tools, like Operandi's own Windows build), each with 3Delight
2.9.220.

## Licence

Apache-2.0 (LICENSE). HydraNSI's licence is in
`usd-plugins/HydraNSI-LICENSE.txt` inside each package. 3Delight is
Illumination Research's, under its own terms.
