#include "../Luma/Imaging/LumaMagick.h"
#include <webp/decode.h>
#include <vector>
#include <cstring>
#include <cstdio>
#include <cstdlib>
#include <cassert>

// A minimal 128x96, uncompressed, 16-bit Bayer DNG. No camera files needed.
static std::vector<uint8_t> ramp() {
    std::vector<uint8_t> t;
    auto put16=[&](uint16_t x){ t.push_back(x&255); t.push_back(x>>8); };
    auto put32=[&](uint32_t x){ put16(x&65535); put16(x>>16); };
    auto tag=[&](int id,int type,int n,int value) {
        put16(id); put16(type); put32(n); put32(value);
    };
    put16(0x4949); put16(42); put32(8); put16(23);
    tag(254,4,1,0); tag(256,4,1,128); tag(257,4,1,96); tag(258,3,1,16);
    tag(259,3,1,1); tag(262,3,1,32803); tag(271,2,5,320); tag(272,2,6,330);
    tag(273,4,1,512); tag(277,3,1,1); tag(278,4,1,96); tag(279,4,1,128*96*2);
    tag(284,3,1,1); tag(33421,3,2,0x20002); tag(33422,1,4,0x02010100);
    tag(50706,1,4,0x401); tag(50707,1,4,0x101); tag(50708,2,11,340);
    tag(50714,3,1,0); tag(50717,4,1,65535); tag(50721,10,9,360);
    tag(50728,5,3,450); tag(50778,3,1,21); put32(0);
    assert(t.size()==290);
    t.resize(360);
    std::memcpy(t.data()+320,"Luma",5);
    std::memcpy(t.data()+330,"Bayer",6);
    std::memcpy(t.data()+340,"Luma Bayer",11);
    for (int n:{32405,-15371,-4985,-9693,18760,415,557,-2040,10570}) {
        put32(n); put32(10000);
    }
    t.resize(450);
    for(int n=0;n<3;++n) {put32(1);put32(1);}
    t.resize(512);
    for(int y=0;y<96;++y)for(int x=0;x<128;++x)put16(2500+x*150);
    return t;
}

int main() {
    auto dng=ramp();
    size_t w=0,h=0; char desc[256]={};
    uint8_t *normal=LumaRaw(dng.data(),dng.size(),&w,&h,0,0,0,desc,sizeof(desc));
    if(!normal) {std::fprintf(stderr,"%s\n",desc); return 1;}
    assert(w==128 && h==96 && normal[3]==255);
    const int mid=4*(48*128+64);
    assert(normal[mid-120]<normal[mid+120]);
    auto brighter=LumaRaw(dng.data(),dng.size(),&w,&h,0,0,1,desc,sizeof(desc));
    assert(brighter && brighter[mid]>normal[mid]);
    std::printf("LibRaw %zux%zu %s, EV 0/+1 red %d/%d\n",w,h,desc,normal[mid],brighter[mid]);
    free(normal);free(brighter);
    assert(!LumaRaw(dng.data(),32,&w,&h,0,0,0,desc,sizeof(desc)) && !w && !h);
    uint8_t opaque[]={255,0,0,255, 128,0,0,128, 0,0,0,0};
    assert(LumaDisplayP3(opaque,3));
    assert(opaque[0]>230 && opaque[0]<238 && opaque[1]>45 && opaque[1]<57);
    assert(opaque[4]>113 && opaque[4]<121 && opaque[7]==128 && opaque[11]==0);
    std::printf("Little CMS Display P3 red %u %u %u, premultiplied alpha OK\n",opaque[0],opaque[1],opaque[2]);
    uint8_t rgba[]={20,40,60,255,128,0,0,128,0,0,0,0};
    for(int lossless:{0,1}) {
        size_t length=0;
        auto file=LumaWebP(rgba,3,1,85,lossless,&length);
        assert(file && length>12 && !std::memcmp(file,"RIFF",4));
        int x,y; auto pixels=WebPDecodeRGBA(file,length,&x,&y);
        assert(pixels && x==3 && y==1 && pixels[7]==128 && pixels[11]==0);
        if(lossless)assert(pixels[4]==255 && !std::memcmp(pixels,rgba,4));
        WebPFree(pixels);LumaWebPFree(file);
    }
    std::puts("WebP lossy and lossless round trips passed");
}
