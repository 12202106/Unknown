include raw-sources.mk
RawSrc = $(addprefix raw/,$(lib_libraw_a_SOURCES))
WebpSrc = $(wildcard webp/src/dec/*.c webp/src/dsp/*.c webp/src/enc/*.c webp/src/utils/*.c webp/sharpyuv/*.c)
CmsSrc = $(wildcard cms/src/*.c)
Objects = $(RawSrc:.cpp=.o) $(WebpSrc:.c=.o) $(CmsSrc:.c=.o)
Options = -O2 -fvisibility=hidden $(PHOTO_FLAGS) -Iraw -Icms/include -Iwebp -Iwebp/src -DUSE_ZLIB

libLumaPhoto.a: $(Objects) PhotoEngines.o
	$(AR) rcs $@ $^

PhotoEngines.o: ../../Native/PhotoEngines.cpp ../../Luma/Imaging/LumaMagick.h photo.dependencies
	$(CXX) $(Options) -std=c++17 -Wall -Wextra -c $< -o $@

%.o: %.cpp photo.dependencies
	$(CXX) $(Options) -std=c++17 -w -c $< -o $@

%.o: %.c photo.dependencies
	$(CC) $(Options) -std=gnu11 -w -c $< -o $@
