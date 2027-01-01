#pragma once
#include <stdint.h>
#include <stddef.h>

// In-place 8-bit sRGB, premultiplied RGBA, tightly packed rows.
int LumaFilter(uint8_t *rgba, size_t length, size_t width, size_t height,
               int operation, double amount);

#ifdef __cplusplus
extern "C" {
#endif
// Native photo I/O. LumaRaw returns a malloc buffer, LumaWebP uses WebPFree.
uint8_t *LumaRaw(const uint8_t *input, size_t length, size_t *width, size_t *height,
                 int whiteBalance, int highlights, double exposure,
                 char *description, size_t capacity);
int LumaDisplayP3(uint8_t *rgba, size_t pixels);
uint8_t *LumaWebP(const uint8_t *rgba, int width, int height,
                  int quality, int lossless, size_t *count);
void LumaWebPFree(void *data);
// Caller owns the returned buffer and releases it with free().
const char *LumaOptions(void);
uint8_t *LumaRun(uint8_t *input, size_t length, size_t *w, size_t *h,
                 const char *line, char *error, size_t capacity);
int LumaCImg(uint8_t *rgba, int w, int h, int operation, double strength);
int LumaScale(const uint8_t *rgba,int w,int h,uint8_t *out,int newW,int newH);
#ifdef __cplusplus
}
#endif
void LumaGrade(uint8_t *rgba, size_t pixels, const uint8_t *table);
