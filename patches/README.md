# Patches to HydraNSI

`scripts/build.sh` applies every `*.patch` here, in name order, to a fresh
HydraNSI checkout (`git apply`). Each patch says at its top what it fixes.

None are needed at HydraNSI 26722ebe (2026-11-04): it builds unchanged
against the OpenUSD 26.08 of Blender's library pack. Only the build is
adapted, outside HydraNSI's sources: `cmake/pxrConfig.cmake` stands in for
the pack's missing OpenUSD CMake config.
