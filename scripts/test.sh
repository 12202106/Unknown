#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
scripts/magick.sh linux
c++ -std=c++17 -O1 -c Luma/Imaging/Extras.cpp -o .build/extras.o
cc -std=c11 -Wall -Wextra -DMAGICKCORE_HDRI_ENABLE=0 -DMAGICKCORE_QUANTUM_DEPTH=8 \
 -I.build/linux -ILuma/Imaging Tests/Imaging.c Luma/Imaging/LumaMagick.c \
 .build/linux/libLumaMagick.a .build/extras.o -lstdc++ -lm -pthread -o .build/test
.build/test
scripts/photo-engines.sh linux
c++ -std=c++17 -O1 -I.build/linux/webp/src Tests/PhotoEngines.cpp .build/linux/libLumaPhoto.a -lpthread -lz -o .build/photo-tests
.build/photo-tests
