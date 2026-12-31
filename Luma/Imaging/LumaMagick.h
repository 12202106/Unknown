#pragma once
#include <stdint.h>
#include <stddef.h>

// In-place 8-bit sRGB, premultiplied RGBA, tightly packed rows.
int LumaFilter(uint8_t *rgba, size_t length, size_t width, size_t height,
               int operation, double amount);

#ifdef __cplusplus
extern "C" {
#endif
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
