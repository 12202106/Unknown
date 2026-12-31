#include "LumaMagick.h"
#include <MagickWand/MagickWand.h>
#include <pthread.h>
#include <math.h>

static pthread_once_t once = PTHREAD_ONCE_INIT;
static void initialize(void) {
    MagickWandGenesis();
    MagickSetResourceLimit(MemoryResource, 192 * 1024 * 1024);
    MagickSetResourceLimit(WidthResource,8192);
    MagickSetResourceLimit(HeightResource,8192);
    MagickSetResourceLimit(ListLengthResource,8);
    MagickSetResourceLimit(MapResource, 0);
    MagickSetResourceLimit(DiskResource, 0);
}

int LumaFilter(uint8_t *rgba, size_t length, size_t w, size_t h,
               int op, double amount) {
    if (!rgba || !w || !h || w > 8192 || h > 8192 || w*h > 12000000 ||
        length != w*h*4 || !isfinite(amount) || fabs(amount) > 100 ||
        op < 0 || op > 8) return 0;
    pthread_once(&once, initialize);
    MagickWand *wand = NewMagickWand();
    if (!wand) return 0;
    for (size_t i=0; i<length; i+=4) {
        unsigned a = rgba[i+3];
        if (a && a != 255)
            for (int k=0; k<3; ++k)
                rgba[i+k] = (rgba[i+k]*255u+a/2)/a;
    }
    MagickBooleanType ok = MagickConstituteImage(wand,w,h,"RGBA",CharPixel,rgba);
    if (ok) {
        MagickSetImageChannelMask(wand, (ChannelType)(RedChannel|GreenChannel|BlueChannel));
        switch (op) {
            case 0: ok=MagickBrightnessContrastImage(wand,amount,0); break;
            case 1: ok=MagickBrightnessContrastImage(wand,0,amount); break;
            case 2: ok=MagickModulateImage(wand,100,100+amount,100); break;
            case 3: ok=MagickBlurImage(wand,0,fmax(0.1,fabs(amount)*0.2)); break;
            case 4: ok=MagickSharpenImage(wand,0,fmax(0.1,fabs(amount)*0.03)); break;
            case 5: ok=MagickModulateImage(wand,100,0,100); break;
            case 6: ok=MagickSepiaToneImage(wand,0.8*QuantumRange); break;
            case 7: ok=MagickNegateImage(wand,MagickFalse); break;
            case 8: ok=MagickAutoLevelImage(wand); break;
        }
    }
    if (ok) ok=MagickExportImagePixels(wand,0,0,w,h,"RGBA",CharPixel,rgba);
    DestroyMagickWand(wand);
    if (!ok) return 0; // Caller discards the work buffer on failure.
    for (size_t i=0; i<length; i+=4)
        for (int k=0; k<3; ++k)
            rgba[i+k]=(rgba[i+k]*rgba[i+3]+127u)/255u;
    return 1;
}

#include <ctype.h>
#include <string.h>
#include <stdio.h>
#include <stdlib.h>

// Only allow single-image operators and local settings. No files, delegates,
// shell, process-wide switches, scripts, environment or indirect arguments.
static const char supported[] =
 " alpha repage blur resize adaptive-blur adaptive-resize adaptive-sharpen auto-gamma auto-level auto-orient "
 " auto-threshold bilateral-blur black-threshold blue-shift border brightness-contrast canny channel charcoal "
 " chop clahe clamp colorize color-matrix colors colorspace color-threshold contrast contrast-stretch convolve "
 " crop cycle depth deskew despeckle distort edge emboss enhance equalize evaluate extent flip floodfill flop "
 " frame function gamma gaussian-blur grayscale implode integral interpolative-resize kmeans kuwahara lat level "
 " level-colors linear-stretch local-contrast magnify mean-shift median mode modulate monochrome morphology "
 " motion-blur negate noise normalize opaque ordered-dither paint posterize raise random-threshold range-threshold "
 " resample roll rotate rotational-blur sample scale segment selective-blur sepia-tone shade shadow sharpen shave "
 " shear sigmoidal-contrast sketch solarize sort-pixels sparse-color splice spread statistic stretch strip swirl "
 " threshold thumbnail tint transparent transpose transverse trim type unique-colors unsharp vignette wave "
 " wavelet-denoise white-balance white-threshold background bordercolor fill fuzz gravity filter virtual-pixel "
 " interpolate compose density dither bias attenuate intensity units black-point-compensation ";

const char *LumaOptions(void) { return supported; }

static int tokenize(char *line, char **args) {
    int count=0;
    char *in=line, *out=line;
    while (*in) {
        if (isspace((unsigned char)*in)) { in++; continue; }
        if (count>=96) return -1;
        args[count++]=out;
        char quote=0;
        while (*in) {
            char ch=*in++;
            if (ch==quote) { quote=0; continue; }
            if (!quote && (ch=='\'' || ch=='"')) { quote=ch; continue; }
            if (!quote && isspace((unsigned char)ch)) break;
            if (strchr("@\x60;$|&/\\[]",ch)) return -1;
            *out++=ch;
        }
        if (quote || out==args[count-1]) return -1;
        *out++=0;
    }
    return count;
}

uint8_t *LumaRun(uint8_t *input,size_t length,size_t *w,size_t *h,
                 const char *line,char *error,size_t capacity) {
    if (!input || !line || !error || !capacity || !w || !h || !*w || !*h ||
        *w>8192 || *h>8192 || *w * *h>12000000 || length!=4 * *w * *h) return NULL;
    char buffer[4096], *args[96];
    snprintf(error,capacity,"Invalid options or quote (limit: 4095 bytes / 96 arguments)");
    if (strlen(line)>=sizeof(buffer)) return NULL;
    strcpy(buffer,line);
    int count=tokenize(buffer,args);
    if (count<=0) return NULL;
    int first=!strcmp(args[0],"magick");
    if (first==count) return NULL;
    pthread_once(&once,initialize);
    MagickCLI *cli=AcquireMagickCLI(NULL,NULL);
    // MagickWand is the documented first member of the upstream CLI wand.
    MagickWand *wand=(MagickWand *)cli;
    uint8_t *output=NULL;
    for (size_t i=0;i<length;i+=4) {
        unsigned a=input[i+3];
        if (a && a!=255)
            for(int j=0;j<3;j++) input[i+j]=(input[i+j]*255u+a/2)/a;
    }
    if (!MagickConstituteImage(wand,*w,*h,"RGBA",CharPixel,input)) goto failed;
    for (int i=first;i<count;) {
        char *op=args[i++];
        char key[100];
        snprintf(key,sizeof(key)," %s ",op+1);
        if (!strchr("+-",*op) || strlen(op)<2 || strlen(op)>90 ||
            !strstr(supported,key) || strchr(op,' ')) {
            snprintf(error,capacity,"Unsupported option: %.80s",op);
            goto done;
        }
        const OptionInfo *info=GetCommandOptionInfo(op);
        if (!info || !info->mnemonic || strcmp(info->mnemonic,op) ||
            info->type<0 || info->type>2 || i+info->type>count ||
            !(info->flags & (SimpleOperatorFlag|ImageInfoOptionFlag|DrawInfoOptionFlag|QuantizeInfoOptionFlag)) ||
            (info->flags & (NoImageOperatorFlag|SpecialOptionFlag|GlobalOptionFlag|DeprecateOptionFlag))) {
            snprintf(error,capacity,"Check arguments: %.80s",op);
            goto done;
        }
        const char *a=info->type>=1 ? args[i] : NULL;
        const char *b=info->type>=2 ? args[i+1] : NULL;
        CLIOption(cli,op,a,b);
        if (MagickGetExceptionType(wand)>=ErrorException || MagickGetNumberImages(wand)!=1) goto failed;
        i+=(int)info->type;
    }
    size_t width=MagickGetImageWidth(wand), height=MagickGetImageHeight(wand);
    if (!width || !height || width>8192 || height>8192 || width*height>12000000) {
        snprintf(error,capacity,"Result exceeds 12 MP / 8192 px");
        goto done;
    }
    if (!MagickTransformImageColorspace(wand,sRGBColorspace)) goto failed;
    output=malloc(width*height*4);
    if (!output || !MagickExportImagePixels(wand,0,0,width,height,"RGBA",CharPixel,output)) {
        free(output); output=NULL; goto failed;
    }
    for(size_t i=0;i<width*height*4;i+=4)
        for(int j=0;j<3;j++) output[i+j]=(output[i+j]*output[i+3]+127u)/255u;
    *w=width; *h=height;
    error[0]=0;
    goto done;
failed: {
        ExceptionType severity;
        char *message=MagickGetException(wand,&severity);
        snprintf(error,capacity,"ImageMagick: %.300s",message ? message : "Operation failed");
        if (message) MagickRelinquishMemory(message);
    }
done:
    DestroyMagickCLI(cli);
    return output;
}

void LumaGrade(uint8_t *rgba, size_t pixels, const uint8_t *table) {
    if (!rgba || !table) return;
    for (size_t i=0;i<pixels;i++,rgba+=4) {
        unsigned a=rgba[3];
        if (!a) continue;
        for (unsigned c=0;c<3;c++) {
            unsigned v=(rgba[c]*255u+a/2)/a;
            rgba[c]=(table[256*c+(v<255 ? v : 255)]*a+127)/255;
        }
    }
}
