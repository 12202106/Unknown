#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=7.1.2-18
archive="$PWD/Vendor/ImageMagick-$version.tar.xz"
mkdir -p .build
if [[ ! -f "$archive" ]]; then
 mkdir -p Vendor
 curl -fLSs --retry 3 "https://download.imagemagick.org/archive/releases/ImageMagick-$version.tar.xz" -o "$archive.part"
 mv "$archive.part" "$archive"
fi
echo "abb85df40f06fddf17d031629c7ad2778a55d478a8bff80d55ffee75c90a3982  $archive" | shasum -a 256 --check
target=${1:-linux}
case "$target" in linux|iphoneos|iphonesimulator) ;; *) echo "Unknown target $target"; exit 1;; esac
out=$PWD/.build/$target
mkdir -p "$out"
cd "$out"
if [[ -f "libLumaMagick.a" && "libLumaMagick.a" -nt ../../scripts/magick.sh ]]; then exit 0; fi
tar -xf "$archive" --strip-components 1
jobs=4
args=()
if [[ "$target" != linux ]]; then
 sdk="$(xcrun --sdk "$target" --show-sdk-path)"
 triple="arm64-apple-ios26.5"
 [[ "$target" != iphonesimulator ]] || triple+="-simulator"
 export CC="$(xcrun --sdk "$target" -f clang)"
 export AR="$(xcrun -f ar)" RANLIB="$(xcrun -f ranlib)"
 export CFLAGS="-O2 -target $triple -isysroot $sdk -fvisibility=hidden"
 export CPPFLAGS="-target $triple -isysroot $sdk"
 # Some Apple SDKs link getentropy but omit the header ImageMagick expects.
 # Use Apple's system random source for its 64-byte request on those SDKs.
 if [[ ! -f "$sdk/usr/include/sys/random.h" ]]; then
   mkdir -p apple-compat/sys
   printf '%s\n' '#include <stdlib.h>' '#define getentropy(p,n) (arc4random_buf((p),(n)),0)' > apple-compat/sys/random.h
   export CPPFLAGS="$CPPFLAGS -I$PWD/apple-compat"
 fi
 export LDFLAGS="-target $triple -isysroot $sdk"
 export PKG_CONFIG_LIBDIR=/nonexistent
 # The release's config.guess has a /usr/bin/sh shebang, absent on macOS.
 build_triplet="$(/bin/sh ./config/config.guess)"
 args+=(--build="$build_triplet" --host=aarch64-apple-darwin)
 # iOS disallows spawning delegate executables.
 export ac_cv_func_fork=no ac_cv_func_vfork=no ac_cv_func_execvp=no ac_cv_func_system=no ac_cv_func_popen=no ac_cv_func_posix_spawnp=no
 jobs="$(sysctl -n hw.logicalcpu)"
 export ac_cv_func_posix_spawn=no
fi
for name in magick-plus-plus bzlib zip zlib zstd djvu fontconfig freetype raqm heic jbig jpeg jxl lcms openjp2 lqr lzma openexr pango png raw tiff webp xml x modules perl utilities gslib; do
 args+=(--without-"$name")
done
./configure "${args[@]}" --prefix="$out/install" --disable-shared --enable-static --disable-openmp --disable-dpc --disable-docs --disable-installed --with-quantum-depth=8 --disable-hdri --enable-zero-configuration > configure.log
make -j"$jobs" MagickWand/libMagickWand-7.Q8.la > make.log
libs=(MagickWand/.libs/libMagickWand-7.Q8.a MagickCore/.libs/libMagickCore-7.Q8.a)
if [[ "$target" == linux ]]; then
 printf 'create libLumaMagick.a\naddlib %s\naddlib %s\nsave\nend\n' "${libs[@]}" | ar -M
else
 xcrun libtool -static -o libLumaMagick.a "${libs[@]}"
fi
