#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ANDROID_DIR="$ROOT/android"
# The Snapdragon toolchain container runs as root while the checkout is owned by
# another uid, so git treats the worktree and submodule as unsafe without this.
git config --global --add safe.directory "$ROOT" || true
NDK_ROOT="${ANDROID_NDK_HOME:-${ANDROID_NDK_ROOT:-}}"
HEXAGON_SDK_ROOT="${HEXAGON_SDK_ROOT:-${HEXAGON_SDK_ROOT_DOCKER:-}}"
HEXAGON_TOOLS_ROOT="${HEXAGON_TOOLS_ROOT:-${HEXAGON_TOOLS_ROOT_DOCKER:-}}"
LLAMA_CPP_COMMIT="${LLAMA_CPP_COMMIT:-09e3dc4ca51e8fc6e1499201c911cff14521d6d9}"

test -n "$NDK_ROOT" && test -d "$NDK_ROOT" || { echo 'ANDROID_NDK_HOME is required'; exit 2; }
test -n "$HEXAGON_SDK_ROOT" && test -d "$HEXAGON_SDK_ROOT" || { echo 'HEXAGON_SDK_ROOT is required'; exit 2; }
test -n "$HEXAGON_TOOLS_ROOT" && test -d "$HEXAGON_TOOLS_ROOT" || { echo 'HEXAGON_TOOLS_ROOT is required'; exit 2; }

SRC="$ANDROID_DIR/llama-native/llama.cpp"
git config --global --add safe.directory "$SRC" || true
BUILD="$ANDROID_DIR/llama-native/build/arm64"
OUT="$ANDROID_DIR/app/src/main/jniLibs/arm64-v8a"
DSP="$ANDROID_DIR/app/src/main/assets/hexagon"
GPU_DEPS="$ANDROID_DIR/llama-native/build/gpu-deps"

if ! git -C "$SRC" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  git clone --filter=blob:none --no-checkout https://github.com/Helldez/llama.cpp.git "$SRC"
fi
git -C "$SRC" fetch --depth 1 origin "$LLAMA_CPP_COMMIT"
git -C "$SRC" checkout --detach "$LLAMA_CPP_COMMIT"
python3 - "$SRC/tools/server/server.cpp" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
source = path.read_text()
start = source.index('    shutdown_handler = [&](int) {\n        mcp_mgr.shutdown();\n        // this will unblock start_loop()')
end = source.index('\n    };', start) + len('\n    };')
handler = source[start:end]
source = source[:start] + source[end:]
anchor = '    // start the HTTP server before loading the model to be able to serve /health requests\n'
assert anchor in source
source = source.replace(anchor, handler + '\n\n' + anchor, 1)
cleanup = '        llama_backend_free();\n    };'
instance_cleanup = source.index('    auto clean_up = [&ctx_http, &ctx_server, &mcp_mgr]() {')
cleanup_pos = source.index(cleanup, instance_cleanup)
source = source[:cleanup_pos] + source[cleanup_pos:].replace(
    cleanup,
    '        llama_backend_free();\n        shutdown_handler = {};\n    };',
    1,
)
path.write_text(source)
PY
ANDROID_NDK_HOME="$NDK_ROOT" ANDROID_PLATFORM=android-24 \
  bash "$ANDROID_DIR/llama-native/android-gpu-deps.sh" "$GPU_DEPS"

NDK_MAJOR="$(sed -n 's/^Pkg.Revision = \([0-9]*\).*/\1/p' "$NDK_ROOT/source.properties")"
cmake -S "$ANDROID_DIR/llama-native" -B "$BUILD" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$NDK_ROOT/build/cmake/android.toolchain.cmake" \
  -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM=android-24 \
  -DANDROID_STL=c++_shared -DCMAKE_BUILD_TYPE=Release \
  -DLLAMA_SOURCE_DIR="$SRC" \
  -DCMAKE_PREFIX_PATH="$GPU_DEPS" \
  -DCMAKE_FIND_ROOT_PATH="$GPU_DEPS;$NDK_ROOT/sysroot" \
  -DVulkan_GLSLC_EXECUTABLE="$NDK_ROOT/shader-tools/linux-x86_64/glslc" \
  -DOpenCL_INCLUDE_DIR="$GPU_DEPS/include" \
  -DOpenCL_LIBRARY="$GPU_DEPS/lib/libOpenCL.so" \
  -DANDROID_SUPPORT_FLEXIBLE_PAGE_SIZES=ON \
  -DPREBUILT_LIB_DIR=android_aarch64 \
  -DHEXAGON_SDK_ROOT="$HEXAGON_SDK_ROOT" \
  -DHEXAGON_TOOLS_ROOT="$HEXAGON_TOOLS_ROOT" \
  -DGGML_HEXAGON_HTP_DEBUG=OFF \
  -DLLAMA_BUILD_IS_DEV=OFF \
  -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_EXAMPLES=OFF -DLLAMA_BUILD_APP=OFF \
  -DLLAMA_BUILD_COMMON=ON -DLLAMA_BUILD_TOOLS=ON -DLLAMA_BUILD_SERVER=ON \
  -DLLAMA_BUILD_UI=OFF -DLLAMA_USE_PREBUILT_UI=OFF -DLLAMA_SUBPROCESS=OFF \
  -DGGML_NATIVE=OFF -DGGML_OPENMP=OFF -DGGML_LLAMAFILE=OFF -DGGML_BACKEND_DL=ON \
  -DGGML_CPU_ALL_VARIANTS=ON \
  -DGGML_VULKAN=ON -DGGML_OPENCL=ON -DGGML_OPENCL_EMBED_KERNELS=ON \
  -DGGML_HEXAGON=ON -DLLAMA_CURL=OFF -DLLAMA_OPENSSL=OFF \
  -DCMAKE_C_FLAGS=-D_GNU_SOURCE -DCMAKE_CXX_FLAGS=-D_GNU_SOURCE \
  -DCMAKE_SHARED_LINKER_FLAGS=-Wl,-z,max-page-size=16384

cmake --build "$BUILD" --target llama_srv_jni llama-server ggml-cpu-android_armv8.0_1 ggml-cpu-android_armv8.2_1 ggml-cpu-android_armv8.2_2 ggml-cpu-android_armv8.6_1 ggml-cpu-android_armv9.0_1 ggml-cpu-android_armv9.2_1 ggml-cpu-android_armv9.2_2 ggml-opencl ggml-vulkan ggml-hexagon htp-v73 htp-v75 htp-v79 htp-v81 --parallel "$(nproc)"

mkdir -p "$OUT" "$DSP"
for file in "$BUILD/bin"/lib*.so; do
  [ -f "$file" ] || continue
  case "$(basename "$file")" in
    libggml-htp-v*.so) continue ;;
  esac
  cp "$file" "$OUT/"
done
test -f "$OUT/libllama_srv_jni.so" || { echo 'Missing libllama_srv_jni.so'; exit 1; }
test -f "$OUT/libllama-server-impl.so" || { echo 'Missing libllama-server-impl.so'; exit 1; }
test "$(find "$OUT" -maxdepth 1 -name 'libggml-cpu-android_*.so' | wc -l)" -ge 7 || { echo 'Missing ARM CPU backend variants'; exit 1; }
cp "$NDK_ROOT/toolchains/llvm/prebuilt/linux-x86_64/sysroot/usr/lib/aarch64-linux-android/libc++_shared.so" "$OUT/"
rm -f "$OUT/libOpenCL.so" "$OUT"/libggml-htp-v*.so
for arch in v73 v75 v79 v81; do
  file="$(find "$BUILD" -type f -name "libggml-htp-$arch.so" -print -quit)"
  test -n "$file" || { echo "Missing Hexagon DSP library v$arch"; exit 1; }
  cp "$file" "$DSP/"
done
echo "Built llama.cpp NPU/GPU/CPU runtime for arm64-v8a (NDK $NDK_MAJOR)."
