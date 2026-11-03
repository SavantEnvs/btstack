# Sanitized static library of BTstack for the fuzz harnesses in test/fuzz (same source set as
# test/fuzz/CMakeLists.txt, minus its hard-coded compiler and flags). Driven by mayhem/build.sh.
cmake_minimum_required(VERSION 3.5)
project(BTstackFuzzLib C)

set(R ${CMAKE_CURRENT_SOURCE_DIR}/..)

# include paths and flags come from mayhem/build.sh via CMAKE_C_FLAGS

file(GLOB SOURCES_SRC       ${R}/src/*.c ${R}/example/sco_demo_util.c)
file(GLOB SOURCES_BLE       ${R}/src/ble/*.c)
file(GLOB SOURCES_GATT      ${R}/src/ble/gatt-service/*.c)
file(GLOB SOURCES_CLASSIC   ${R}/src/classic/*.c)
file(GLOB SOURCES_MESH      ${R}/src/mesh/*.c)
file(GLOB SOURCES_BLUEDROID ${R}/3rd-party/bluedroid/encoder/srce/*.c ${R}/3rd-party/bluedroid/decoder/srce/*.c)
file(GLOB SOURCES_MD5       ${R}/3rd-party/md5/md5.c)
file(GLOB SOURCES_UECC      ${R}/3rd-party/micro-ecc/uECC.c)
file(GLOB SOURCES_YXML      ${R}/3rd-party/yxml/yxml.c)
file(GLOB SOURCES_HXCMOD    ${R}/3rd-party/hxcmod-player/*.c ${R}/3rd-party/hxcmod-player/mods/*.c)
file(GLOB SOURCES_RIJNDAEL  ${R}/3rd-party/rijndael/rijndael.c)
file(GLOB SOURCES_POSIX     ${R}/platform/posix/*.c)
file(GLOB SOURCES_LC3_GOOGLE ${R}/3rd-party/lc3-google/src/*.c)

list(REMOVE_ITEM SOURCES_BLE   ${R}/src/ble/le_device_db_memory.c)
list(REMOVE_ITEM SOURCES_POSIX ${R}/platform/posix/le_device_db_fs.c)

set(SOURCES
    ${SOURCES_MD5} ${SOURCES_YXML} ${SOURCES_BLUEDROID} ${SOURCES_POSIX} ${SOURCES_RIJNDAEL}
    ${SOURCES_SRC} ${SOURCES_BLE} ${SOURCES_GATT} ${SOURCES_MESH} ${SOURCES_CLASSIC}
    ${SOURCES_UECC} ${SOURCES_HXCMOD} ${SOURCES_LC3_GOOGLE}
)
list(SORT SOURCES)

add_library(btstack STATIC ${SOURCES})
