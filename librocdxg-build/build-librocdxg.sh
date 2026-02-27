#!/bin/bash

#############################################################################
# librocdxg Build Script for WSL2
#
# Clones and builds the librocdxg library (WSL-specific ROCm library)
# from the develop branch. The built library is output to librocdxg-build/lib/
# so Docker images can COPY it in.
#
# Prerequisites:
#   - CMake, make, gcc/g++ installed on the WSL host
#   - Windows SDK headers accessible (auto-detected or set WIN_SDK_PATH)
#
# Usage:
#   ./librocdxg-build/build-librocdxg.sh
#
#############################################################################

set -e
set -o pipefail

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_DIR="${SCRIPT_DIR}/build"
OUTPUT_DIR="${SCRIPT_DIR}/lib"
REPO_URL="https://github.com/AmpereComputing/librocdxg.git"
BRANCH="develop"

print_step() { echo -e "${CYAN}=> $1${NC}"; }
print_success() { echo -e "${GREEN}OK: $1${NC}"; }
print_error() { echo -e "${RED}ERROR: $1${NC}"; }
print_warn() { echo -e "${YELLOW}WARN: $1${NC}"; }

# Check prerequisites
for cmd in cmake make gcc g++; do
    if ! command -v "$cmd" &>/dev/null; then
        print_error "$cmd is required but not found. Please install it."
        exit 1
    fi
done

# Auto-detect Windows SDK path if not set
if [ -z "${WIN_SDK_PATH}" ]; then
    # Common WSL mount points for Windows SDK
    for candidate in \
        /mnt/c/Program\ Files\ \(x86\)/Windows\ Kits/10/Include \
        /mnt/c/Program\ Files/Windows\ Kits/10/Include; do
        if [ -d "$candidate" ]; then
            # Find the latest SDK version
            SDK_VERSION=$(ls -1 "$candidate" | sort -V | tail -1)
            if [ -n "$SDK_VERSION" ]; then
                WIN_SDK_PATH="$candidate/$SDK_VERSION"
                break
            fi
        fi
    done
fi

if [ -n "${WIN_SDK_PATH}" ]; then
    print_step "Using Windows SDK at: ${WIN_SDK_PATH}"
else
    print_warn "Windows SDK path not found. Build may fail if headers are needed."
    print_warn "Set WIN_SDK_PATH environment variable to specify it manually."
fi

# Clone or update repository
print_step "Preparing librocdxg source..."
if [ -d "${BUILD_DIR}/librocdxg" ]; then
    print_step "Updating existing librocdxg clone..."
    cd "${BUILD_DIR}/librocdxg"
    git fetch origin
    git checkout "${BRANCH}"
    git pull origin "${BRANCH}"
else
    print_step "Cloning librocdxg (${BRANCH} branch)..."
    mkdir -p "${BUILD_DIR}"
    git clone --branch "${BRANCH}" "${REPO_URL}" "${BUILD_DIR}/librocdxg"
    cd "${BUILD_DIR}/librocdxg"
fi

# Build
print_step "Building librocdxg..."
mkdir -p build
cd build

CMAKE_ARGS="-DCMAKE_BUILD_TYPE=Release"
if [ -n "${WIN_SDK_PATH}" ]; then
    CMAKE_ARGS="${CMAKE_ARGS} -DWIN_SDK_PATH=${WIN_SDK_PATH}"
fi

cmake .. ${CMAKE_ARGS}
make -j"$(nproc)"

# Copy built libraries to output directory
print_step "Copying built libraries to ${OUTPUT_DIR}..."
mkdir -p "${OUTPUT_DIR}"

# Copy all shared libraries
find . -name "*.so*" -exec cp -v {} "${OUTPUT_DIR}/" \;

if [ -z "$(ls -A "${OUTPUT_DIR}" 2>/dev/null)" ]; then
    print_warn "No .so files found in build output. Checking for other library formats..."
    find . -name "*.a" -exec cp -v {} "${OUTPUT_DIR}/" \;
fi

print_success "librocdxg build complete!"
print_success "Libraries are in: ${OUTPUT_DIR}"
echo ""
echo "Next steps:"
echo "  1. Verify the libraries exist in ${OUTPUT_DIR}"
echo "  2. Build Docker images: docker build -f Dockerfiles/Dockerfile.comfyui-rocm7.2 ."
