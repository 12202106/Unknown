#include <sys/time.h>
#include <unistd.h>
#include "LumaMagick.h"
#define cimg_display 0
#define cimg_OS 0
#define cimg_verbosity 0
#define cimg_no_system_calls
#include "../../Vendor/CImg.h"
#define STB_IMAGE_RESIZE_IMPLEMENTATION
#include "../../Vendor/stb_image_resize2.h"

static bool valid(int w,int h) {
    return w>0 && h>0 && w<=8192 && h<=8192 && w*h<=12000000;
}

int LumaScale(const uint8_t *rgba,int w,int h,uint8_t *out,int nw,int nh) {
    if (!rgba || !out || !valid(w,h) || !valid(nw,nh)) return 0;
    return stbir_resize_uint8_linear(rgba,w,h,0,out,nw,nh,0,STBIR_RGBA_PM)!=nullptr;
}

int LumaCImg(uint8_t *rgba,int w,int h,int mode,double amount) {
    if (!rgba || !valid(w,h) || amount<0 || amount>100 || !std::isfinite(amount)) return 0;
    try {
        using namespace cimg_library;
        // Process each channel separately to bound peak memory.
        for (int c=0;c<3;++c) {
            CImg<unsigned char> channel(w,h);
            for (int i=0;i<w*h;++i) {
                const int a=rgba[4*i+3];
                channel[i]=a ? (rgba[4*i+c]*255+a/2)/a : 0;
            }
            switch(mode) {
                case 0: channel.blur_median(amount>60 ? 5 : 3,(float)amount); break;
                case 1: channel.sharpen((float)amount/2,true); break;
                case 2: channel.erode(1+2*(int)(amount/10)); break;
                case 3: channel.dilate(1+2*(int)(amount/10)); break;
                default: return 0;
            }
            for (int i=0;i<w*h;++i) rgba[4*i+c]=(channel[i]*rgba[4*i+3]+127)/255;
        }
        return 1;
    } catch (...) { return 0; }
}
