# SPDX-License-Identifier: AGPL-3.0-or-later
# Toolchain CMake pour Kindle firmware >= 5.16.3 (hard-float), koxtoolchain "kindlehf".
# Usage: cmake -DCMAKE_TOOLCHAIN_FILE=cmake/toolchain-kindlehf.cmake -DKOX_ROOT=<.../x-tools/arm-kindlehf-linux-gnueabihf>
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR arm)
set(KOX_TRIPLET arm-kindlehf-linux-gnueabihf)
if(NOT KOX_ROOT)
  set(KOX_ROOT "$ENV{KOX_ROOT}")
endif()
set(CMAKE_SYSROOT "${KOX_ROOT}/${KOX_TRIPLET}/sysroot")
set(CMAKE_C_COMPILER   "${KOX_ROOT}/bin/${KOX_TRIPLET}-gcc")
set(CMAKE_CXX_COMPILER "${KOX_ROOT}/bin/${KOX_TRIPLET}-g++")
set(CMAKE_AR     "${KOX_ROOT}/bin/${KOX_TRIPLET}-gcc-ar" CACHE FILEPATH "")
set(CMAKE_RANLIB "${KOX_ROOT}/bin/${KOX_TRIPLET}-gcc-ranlib" CACHE FILEPATH "")
set(CMAKE_STRIP  "${KOX_ROOT}/bin/${KOX_TRIPLET}-strip" CACHE FILEPATH "")
# Flags alignés sur ceux de KOReader pour kindlehf (Cortex-A7/A9, NEON, hard-float).
set(KOX_ARCH_FLAGS "-march=armv7-a -mtune=cortex-a7 -mfpu=neon -mfloat-abi=hard -mthumb")
set(CMAKE_C_FLAGS_INIT   "${KOX_ARCH_FLAGS}")
set(CMAKE_CXX_FLAGS_INIT "${KOX_ARCH_FLAGS}")
# libstdc++/libgcc liés statiquement: le binaire ne dépend que de la glibc du firmware.
set(CMAKE_EXE_LINKER_FLAGS_INIT "-static-libstdc++ -static-libgcc -Wl,--gc-sections -Wl,-O1")
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
