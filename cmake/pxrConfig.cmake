# A stand-in pxrConfig.cmake for the OpenUSD in Blender's library pack,
# which ships one monolithic library (libusd_ms) and no CMake config.
# HydraNSI's find_package(pxr CONFIG) finds this (scripts/build.sh points
# pxr_DIR here) and links its per-library names (tf, hd, usdImaging...),
# which all become libusd_ms.
#
# Needs LIBRARY_PACK: the pack's platform folder (lib/macos_arm64).
if(NOT LIBRARY_PACK)
	message(FATAL_ERROR "Set LIBRARY_PACK to Blender's library pack folder")
endif()

set(_usd "${LIBRARY_PACK}/usd")
find_library(PXR_USD_MS NAMES usd_ms PATHS "${_usd}/lib" NO_DEFAULT_PATH REQUIRED)
# Python's headers: python/include/python3.X on macOS and Linux,
# python/3XX/include on Windows.
file(GLOB _python_include LIST_DIRECTORIES true "${LIBRARY_PACK}/python/include/python3*")
if(NOT _python_include)
	file(GLOB _python_include LIST_DIRECTORIES true "${LIBRARY_PACK}/python/3*/include")
endif()

# PXR_VERSION as OpenUSD's own config gives it (2608 for 0.26.08).
file(STRINGS "${_usd}/include/pxr/pxr.h" _pxr_h REGEX "define PXR_(MAJOR|MINOR|PATCH)_VERSION")
string(REGEX REPLACE ".*PXR_MAJOR_VERSION ([0-9]+).*" "\\1" _major "${_pxr_h}")
string(REGEX REPLACE ".*PXR_MINOR_VERSION ([0-9]+).*" "\\1" _minor "${_pxr_h}")
string(REGEX REPLACE ".*PXR_PATCH_VERSION ([0-9]+).*" "\\1" _patch "${_pxr_h}")
math(EXPR PXR_VERSION "${_major} * 10000 + ${_minor} * 100 + ${_patch}")
set(pxr_FOUND TRUE)
set(PXR_INCLUDE_DIRS "${_usd}/include")
set(PXR_LIBRARIES usd_ms)

# OpenUSD's headers include TBB's, Python's and MaterialX's.
if(NOT TARGET pxr_usd_ms)
	add_library(pxr_usd_ms INTERFACE IMPORTED)
	set_target_properties(pxr_usd_ms PROPERTIES
		INTERFACE_INCLUDE_DIRECTORIES
			"${_usd}/include;${LIBRARY_PACK}/tbb/include;${LIBRARY_PACK}/materialx/include;${_python_include}"
		INTERFACE_LINK_LIBRARIES "${PXR_USD_MS}")
endif()

foreach(_lib ar arch cameraUtil plug tf vt gf js work hf hd hdsi usd usdGeom usdLux
		usdRender usdShade sdf sdr ndr trace pxOsd usdImaging)
	if(NOT TARGET ${_lib})
		add_library(${_lib} INTERFACE IMPORTED)
		set_target_properties(${_lib} PROPERTIES INTERFACE_LINK_LIBRARIES pxr_usd_ms)
	endif()
endforeach()
