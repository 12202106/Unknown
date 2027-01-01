# Third-party code

* CImg.h from [CImg 3.5.5](https://github.com/GreycLab/CImg/blob/v.3.5.5/CImg.h), copyright David Tschumperlé and contributors. Unmodified source, used under CeCILL-C 1.0. See Luma/Imaging/CImg-license.txt. System calls and display support are disabled at build time.
* stb_image_resize2.h from [stb f0569113](https://github.com/nothings/stb/blob/f0569113c93ad095470c54bf34a17b36646bbbb5/stb_image_resize2.h) under the MIT license. See Luma/Imaging/stb-LICENSE.txt.
* The included unmodified [ImageMagick 7.1.2-18 source](https://download.imagemagick.org/archive/releases/ImageMagick-7.1.2-18.tar.xz) is verified with SHA-256 by the build script. A missing source archive is downloaded from that URL. See Luma/Imaging/ImageMagick-LICENSE.txt.

## Photo development and export

* [LibRaw 0.22.1](https://www.libraw.org/data/LibRaw-0.22.1.tar.gz), copyright LibRaw LLC and contributors. The original distribution, including all corresponding source, ships as `LibRaw-0.22.1.tar.gz`. We use the CDDL 1.0 option. See `Luma/Imaging/LibRaw-license.txt`. This build enables zlib. No external JPEG, RawSpeed, DNG SDK or JPEG 2000 dependency is enabled.
* [Little CMS 2.18](https://codeload.github.com/mm2/Little-CMS/tar.gz/refs/tags/lcms2.18), copyright Marti Maria Saguer, MIT. The upstream tag archive is stored as `lcms2.18.tar.gz`. See `Luma/Imaging/LittleCMS-license.txt`.
* [libwebp 1.6.0](https://storage.googleapis.com/downloads.webmproject.org/releases/webp/libwebp-1.6.0.tar.gz), copyright Google and contributors. The upstream distribution ships as `libwebp-1.6.0.tar.gz`. See `Luma/Imaging/WebP-license.txt` for the license and patent grant.

`scripts/photo-engines.sh` verifies all three archives before building. `scripts/Photo.mk` only compiles the library sources and the in-memory bridge. The app does not run any bundled executable or download code at runtime.

