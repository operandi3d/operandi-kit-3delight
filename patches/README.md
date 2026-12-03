# Patches to HydraNSI

`scripts/build.sh` applies every `*.patch` here, in name order, to a fresh
HydraNSI checkout (`git apply`). Each patch says at its top what it fixes.

At HydraNSI 26722ebe (2026-11-04) it builds unchanged against the
OpenUSD 26.08 of Blender's library pack; only the build is adapted,
outside HydraNSI's sources: `cmake/pxrConfig.cmake` stands in for the
pack's missing OpenUSD CMake config.

- `0001-linux-find-loaded-lib3delight.patch` (Linux only): Operandi's
  Hydra helper loads the user's `lib3delight.so` by its full path before
  the plug-in. 3Delight's library has no SONAME, so HydraNSI's
  `dlopen("lib3delight.so")` misses that copy and 3Delight reports itself
  unsupported unless `DELIGHT` is set. The patch sets `DELIGHT` (when
  unset) to the install of the copy already loaded, so HydraNSI opens that
  same file. macOS and Windows find the loaded library by name already.
