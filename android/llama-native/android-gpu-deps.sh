#!/usr/bin/env bash
set -euo pipefail
PREFIX="${1:?usage: android-gpu-deps.sh <prefix>}"
NDK="${ANDROID_NDK_HOME:-${ANDROID_NDK_ROOT:-}}"
test -n "$NDK" && test -d "$NDK" || { echo 'ANDROID_NDK_HOME is required'; exit 2; }
PLATFORM="${ANDROID_PLATFORM:-android-24}"
VULKAN_HEADERS_TAG=vulkan-sdk-1.4.357.0
SPIRV_HEADERS_TAG=vulkan-sdk-1.4.357.0
OPENCL_HEADERS_TAG=v2025.07.22
OPENCL_ICD_LOADER_TAG=v2025.07.22
mkdir -p "$PREFIX/src"
PREFIX="$(cd "$PREFIX" && pwd)"
fetch() { if [ ! -d "$3/.git" ]; then git clone --quiet --depth 1 --branch "$2" "https://github.com/KhronosGroup/$1" "$3"; fi; }
fetch Vulkan-Headers "$VULKAN_HEADERS_TAG" "$PREFIX/src/Vulkan-Headers"
fetch SPIRV-Headers "$SPIRV_HEADERS_TAG" "$PREFIX/src/SPIRV-Headers"
fetch OpenCL-Headers "$OPENCL_HEADERS_TAG" "$PREFIX/src/OpenCL-Headers"
fetch OpenCL-ICD-Loader "$OPENCL_ICD_LOADER_TAG" "$PREFIX/src/OpenCL-ICD-Loader"
for repo in Vulkan-Headers SPIRV-Headers OpenCL-Headers; do
  cmake -S "$PREFIX/src/$repo" -B "$PREFIX/src/$repo/build" -G Ninja \
    -DCMAKE_INSTALL_PREFIX="$PREFIX" -DBUILD_TESTING=OFF \
    -DOPENCL_HEADERS_BUILD_TESTING=OFF -DOPENCL_HEADERS_BUILD_CXX_TESTS=OFF
  cmake --build "$PREFIX/src/$repo/build" --parallel "$(nproc)"
  cmake --install "$PREFIX/src/$repo/build"
done
cmake -S "$PREFIX/src/OpenCL-ICD-Loader" -B "$PREFIX/src/OpenCL-ICD-Loader/build" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$NDK/build/cmake/android.toolchain.cmake" \
  -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM="$PLATFORM" -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="$PREFIX" -DCMAKE_INSTALL_LIBDIR=lib \
  -DOPENCL_ICD_LOADER_HEADERS_DIR="$PREFIX/include" -DBUILD_TESTING=OFF \
  -DOPENCL_ICD_LOADER_BUILD_TESTING=OFF
cmake --build "$PREFIX/src/OpenCL-ICD-Loader/build" --parallel "$(nproc)"
cmake --install "$PREFIX/src/OpenCL-ICD-Loader/build"
HOST=linux-x86_64
cat > "$PREFIX/cmake-flags" <<EOF
-DCMAKE_FIND_ROOT_PATH=$PREFIX
-DVulkan_GLSLC_EXECUTABLE=$NDK/shader-tools/$HOST/glslc
-DOpenCL_INCLUDE_DIR=$PREFIX/include
-DOpenCL_LIBRARY=$PREFIX/lib/libOpenCL.so
EOF
