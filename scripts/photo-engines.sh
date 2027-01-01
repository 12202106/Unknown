#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
target=${1:-linux}
case "$target" in linux|iphoneos|iphonesimulator) ;; *) exit 2;; esac
(
  cd Vendor
  shasum -a 256 --check <<'HASHES'
a789dc4e2409e2901d93793a4e0b80c7b49d0d97cf6ad71c850eb7616acfd786  LibRaw-0.22.1.tar.gz
4f52a4459a93ac02b88e49b04dc0679e52fc92d36d3b722e5a1a44dbe8118236  lcms2.18.tar.gz
e4ab7009bf0629fd11982d4c2aa83964cf244cffba7347ecd39019a9e38c4564  libwebp-1.6.0.tar.gz
HASHES
)
out=".build/$target"
mkdir -p "$out"
export CC=cc CXX=c++ AR=ar PHOTO_FLAGS=""
if [[ "$target" != linux ]]; then
    sdk="$(xcrun --sdk "$target" --show-sdk-path)"
    triple="arm64-apple-ios26.5"
    [[ "$target" != iphonesimulator ]] || triple+="-simulator"
    export CC="$(xcrun --sdk "$target" -f clang)" CXX="$(xcrun --sdk "$target" -f clang++)" AR="$(xcrun -f ar)"
    export PHOTO_FLAGS="-target $triple -isysroot \"$sdk\""
fi
cd "$out"
if [[ ! -f photo.dependencies || ../../scripts/photo-engines.sh -nt photo.dependencies || ../../scripts/Photo.mk -nt photo.dependencies ]]; then
    for pair in raw:LibRaw-0.22.1 cms:lcms2.18 webp:libwebp-1.6.0; do
        dir=${pair%%:*}
        mkdir -p "$dir"
        tar -xzf "../../Vendor/${pair#*:}.tar.gz" -C "$dir" --strip-components 1
    done
    sed -n '/^lib_libraw_a_SOURCES =/,/^$/p' raw/Makefile.am > raw-sources.mk
    grep -q 'src/libraw_c_api.cpp' raw-sources.mk
    touch photo.dependencies
fi
make -j4 -f ../../scripts/Photo.mk
