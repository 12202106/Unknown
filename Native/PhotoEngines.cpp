#include "../Luma/Imaging/LumaMagick.h"
#include <libraw/libraw.h>
#include <lcms2.h>
#include <webp/encode.h>
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <memory>
#include <vector>

namespace {
struct Profile {
    cmsHPROFILE h;
    explicit Profile(cmsHPROFILE value) : h(value) {}
    ~Profile() { if (h) cmsCloseProfile(h); }
    Profile(const Profile&) = delete;
};
struct Transform {
    cmsHTRANSFORM h;
    explicit Transform(cmsHTRANSFORM value) : h(value) {}
    ~Transform() { if (h) cmsDeleteTransform(h); }
    Transform(const Transform&) = delete;
};
const cmsCIExyY d65 = {0.3127,0.3290,1.0};
const cmsCIExyYTRIPLE p3 = {{0.68,0.32,1},{0.265,0.690,1},{0.15,0.06,1}};
const cmsCIExyYTRIPLE rec709 = {{0.64,0.33,1},{0.30,0.60,1},{0.15,0.06,1}};
}

int LumaDisplayP3(uint8_t *rgba, size_t pixels) {
    if (!rgba || !pixels || pixels > 12000000) return 0;
    Profile srgb(cmsCreate_sRGBProfile());
    if (!srgb.h) return 0;
    auto *trc = static_cast<cmsToneCurve *>(cmsReadTag(srgb.h,cmsSigRedTRCTag));
    if (!trc) return 0;
    cmsToneCurve *curves[] = {trc,trc,trc};
    Profile target(cmsCreateRGBProfile(&d65,&p3,curves));
    if (!target.h) return 0;
    Transform toP3(cmsCreateTransform(srgb.h,TYPE_RGBA_8_PREMUL,target.h,TYPE_RGBA_8_PREMUL,
                                      INTENT_RELATIVE_COLORIMETRIC,cmsFLAGS_COPY_ALPHA));
    if (!toP3.h) return 0;
    cmsDoTransform(toP3.h,rgba,rgba,static_cast<cmsUInt32Number>(pixels));
    return 1;
}

uint8_t *LumaRaw(const uint8_t *input, size_t length, size_t *width, size_t *height,
                 int wb, int highlights, double ev, char *desc, size_t capacity) {
    if (!width || !height) return nullptr;
    *width = *height = 0;
    auto fail = [&](const char *message)->uint8_t * {
        if (desc && capacity) std::snprintf(desc,capacity,"%s",message);
        return nullptr;
    };
    if (!input || length < 64 || length > 96000000 || wb<0 || wb>2 || highlights<0 ||
        highlights>2 || !std::isfinite(ev) || std::abs(ev)>2)
        return fail("Invalid RAW parameters");
    try {
        LibRaw raw;
        raw.imgdata.rawparams.max_raw_memory_mb = 320;
        int status = raw.open_buffer(input,length);
        if (status) return fail(libraw_strerror(status));
        const auto &s = raw.imgdata.sizes;
        const uint64_t area = uint64_t(s.raw_width)*s.raw_height;
        if (area == 0 || area > 56000000 || s.raw_width>18000 || s.raw_height>18000)
            return fail("RAW sensor size exceeds working limit");
        auto &p = raw.imgdata.params;
        p.half_size = area > 12000000 || s.raw_width>8192 || s.raw_height>8192;
        p.use_camera_wb = wb == 0;
        p.use_auto_wb = wb == 1;
        p.highlight = highlights == 0 ? 0 : (highlights == 1 ? 2 : 5);
        p.user_qual = 3;
        p.output_color = 1; // sRGB primaries, linear 16-bit transfer into Little CMS
        p.gamm[0] = p.gamm[1] = 1;
        p.no_auto_bright = 1;
        p.output_bps = 16;
        p.exp_correc = ev != 0;
        p.exp_shift = float(std::exp2(ev));
        p.exp_preser = 0.5f;
        status = raw.unpack();
        if (status) return fail(libraw_strerror(status));
        status = raw.dcraw_process();
        if (status) return fail(libraw_strerror(status));
        int w=0,h=0,colors=0,bits=0;
        raw.get_mem_image_format(&w,&h,&colors,&bits);
        if (w<=0 || h<=0 || w>10000 || h>10000 || int64_t(w)*h>15000000 || colors!=3 || bits!=16)
            return fail("Unsupported RAW dimensions or channel layout");
        std::vector<uint16_t> linear(size_t(w)*h*3);
        status = raw.copy_mem_image(linear.data(),w*6,0);
        if (status) return fail(libraw_strerror(status));
        if (desc && capacity) {
            const auto &id = raw.imgdata.idata;
            const auto &m = raw.imgdata.other;
            std::snprintf(desc,capacity,"%.40s %.50s  ·  ISO %.0f  ·  %.0f mm  ·  f/%.1f",
                          id.make,id.model,m.iso_speed,m.focal_len,m.aperture);
        }
        raw.recycle();
        cmsToneCurve *gamma = cmsBuildGamma(nullptr,1.0);
        if (!gamma) return fail("Cannot allocate transfer function");
        cmsToneCurve *curves[] = {gamma,gamma,gamma};
        Profile source(cmsCreateRGBProfile(&d65,&rec709,curves));
        cmsFreeToneCurve(gamma);
        Profile dest(cmsCreate_sRGBProfile());
        if (!source.h || !dest.h) return fail("Cannot initialize ICC profiles");
        Transform toRGB(cmsCreateTransform(source.h,TYPE_RGB_16,dest.h,TYPE_RGBA_8,
                                          INTENT_RELATIVE_COLORIMETRIC,0));
        if (!toRGB.h) return fail("Cannot convert RAW colors");
        std::unique_ptr<uint8_t,decltype(&std::free)> out(
            static_cast<uint8_t *>(std::malloc(size_t(w)*h*4)),std::free);
        if (!out) return fail("Insufficient memory");
        cmsDoTransform(toRGB.h,linear.data(),out.get(),w*h);
        for(int i=0;i<w*h;i++) out.get()[4*i+3]=255;
        *width=w; *height=h;
        return out.release();
    } catch (...) { return fail("RAW decode failed"); }
}

uint8_t *LumaWebP(const uint8_t *rgba, int w, int h, int quality, int lossless, size_t *count) {
    if (!count) return nullptr;
    *count=0;
    if (!rgba || w<=0 || h<=0 || w>8192 || h>8192 || w*h>12000000 || quality<0 || quality>100)
        return nullptr;
    try {
        std::vector<uint8_t> straight(size_t(w)*h*4);
        for(int i=0;i<w*h;i++) {
            int a=rgba[4*i+3];
            straight[4*i+3]=uint8_t(a);
            for(int c=0;c<3;c++)
                straight[4*i+c]=a ? std::min(255,(255*rgba[4*i+c]+a/2)/a) : 0;
        }
        uint8_t *data=nullptr;
        *count=lossless ? WebPEncodeLosslessRGBA(straight.data(),w,h,w*4,&data)
                        : WebPEncodeRGBA(straight.data(),w,h,w*4,float(quality),&data);
        return data;
    } catch (...) { return nullptr; }
}
void LumaWebPFree(void *data) { WebPFree(data); }
