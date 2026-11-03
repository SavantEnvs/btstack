#!/usr/bin/env bash
#
# mayhem/build.sh — build BTstack's fuzz harnesses (test/fuzz/fuzz_*.c) and its CppUTest suites.
# Runs in the commit image as `mayhem` in /mayhem; the base image exports CC, SANITIZER_FLAGS,
# LIB_FUZZING_ENGINE, STANDALONE_FUZZ_MAIN, DEBUG_FLAGS (see mayhem-repo-integration template).
set -euo pipefail

[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH

: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${MAYHEM_JOBS:=$(nproc)}"
export SANITIZER_FLAGS DEBUG_FLAGS CC CXX LIB_FUZZING_ENGINE MAYHEM_JOBS

cd "$SRC"
OUT=/mayhem
BUILD="$SRC/build/fuzz"

# test/fuzz/btstack_config.h first: it is the config the harnesses are written against.
INCS="-I$SRC/test/fuzz -I$SRC/3rd-party/micro-ecc -I$SRC/3rd-party/bluedroid/decoder/include
 -I$SRC/3rd-party/bluedroid/encoder/include -I$SRC/3rd-party/md5 -I$SRC/3rd-party/lc3-google/include
 -I$SRC/3rd-party/hxcmod-player -I$SRC/3rd-party/hxcmod-player/mod -I$SRC/3rd-party/lwip/core/src/include
 -I$SRC/3rd-party/lwip/dhcp-server -I$SRC/3rd-party/rijndael -I$SRC/3rd-party/yxml
 -I$SRC/3rd-party/tinydir -I$SRC/src -I$SRC/platform/posix -I$SRC/platform/embedded
 -I$SRC/platform/lwip -I$SRC/platform/lwip/port"
INCS=$(echo $INCS)   # one line: CMake truncates CMAKE_C_FLAGS at a newline

# 1) The project, sanitized + DWARF 3 + libFuzzer coverage instrumentation (fuzzer-no-link, so the
#    library code carries SanCov edges even when linked into the -standalone reproducers).
FUZZ_CFLAGS="$SANITIZER_FLAGS $DEBUG_FLAGS -fsanitize=fuzzer-no-link"
rm -rf "$BUILD"
cmake -S mayhem -B "$BUILD" -G "Unix Makefiles" \
    -DCMAKE_C_COMPILER="$CC" -DCMAKE_BUILD_TYPE= \
    -DCMAKE_C_FLAGS="$FUZZ_CFLAGS $INCS"
cmake --build "$BUILD" -j"$MAYHEM_JOBS"
LIB="$BUILD/libbtstack.a"

# 2) Harnesses, each linked twice: libFuzzer engine and the run-once standalone driver.
#    mayhem/harnesses/<name>.c, when present, replaces test/fuzz/<name>.c (we cannot edit upstream files).
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -c mayhem/lsan_off.c -o "$BUILD/lsan_off.o"
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -c "$STANDALONE_FUZZ_MAIN" -o "$BUILD/standalone_main.o"

# fuzz_l2cap mocks most of HCI, so it links a hand-picked source subset instead of the whole library.
L2CAP_SRCS="src/l2cap.c src/l2cap_signaling.c src/btstack_run_loop.c src/btstack_util.c
 src/btstack_linked_list.c src/btstack_memory.c src/btstack_memory_pool.c src/hci_cmd.c src/hci_dump.c"
for f in platform/posix/*.c; do
    [ "$f" = platform/posix/le_device_db_fs.c ] || L2CAP_SRCS="$L2CAP_SRCS $f"
done

for src in test/fuzz/fuzz_*.c; do
    name=$(basename "$src" .c)
    [ ! -f "mayhem/harnesses/$name.c" ] || src="mayhem/harnesses/$name.c"   # patched copy (additive; see its header)
    if [ "$name" = fuzz_l2cap ]; then
        deps="$L2CAP_SRCS"; libs=""
    else
        deps=""; libs="$LIB"
    fi
    # shellcheck disable=SC2086
    $CC $FUZZ_CFLAGS $INCS $LIB_FUZZING_ENGINE "$src" $deps "$BUILD/lsan_off.o" $libs -lm -o "$OUT/$name"
    # shellcheck disable=SC2086
    $CC $SANITIZER_FLAGS $DEBUG_FLAGS -fsanitize=fuzzer-no-link $INCS "$src" $deps \
        "$BUILD/standalone_main.o" "$BUILD/lsan_off.o" $libs -lm -o "$OUT/$name-standalone"
done

# 3) The project's own CppUTest suites (mayhem/tests.list), built by upstream's Makefiles with
#    upstream's normal flags into test/<dir>/build-asan/ (gitignored); test.sh only runs them.
mkdir -p test/hfp/results
while read -r dir bins; do
    case "$dir" in ''|'#'*) continue ;; esac
    targets=""
    for b in $bins; do targets="$targets build-asan/$b"; done
    # shellcheck disable=SC2086
    make -C "test/$dir" -j"$MAYHEM_JOBS" $targets
done < mayhem/tests.list
