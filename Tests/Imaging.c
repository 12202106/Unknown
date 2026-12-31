#include <stdlib.h>
#include "LumaMagick.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>

#include <MagickWand/MagickWand.h>

static void checkOptions(void) {
    char names[4096];
    assert(strlen(LumaOptions()) < sizeof(names));
    strcpy(names,LumaOptions());
    size_t total=0;
    for (char *name=strtok(names," "); name; name=strtok(NULL," ")) {
        char op[100];
        snprintf(op,sizeof(op),"-%s",name);
        const OptionInfo *info=GetCommandOptionInfo(op);
        assert(info && info->mnemonic && strcmp(info->mnemonic,op)==0);
        assert(info->type>=0 && info->type<=2);
        assert(info->flags & (SimpleOperatorFlag|ImageInfoOptionFlag|DrawInfoOptionFlag|QuantizeInfoOptionFlag));
        assert(!(info->flags & (NoImageOperatorFlag|SpecialOptionFlag|GlobalOptionFlag|DeprecateOptionFlag)));
        total++;
    }
    assert(total==134);
    printf("%zu options matched upstream metadata\n",total);
}

int main(void) {
    unsigned char original[] = {210,50,30,255, 20,40,80,128, 0,0,0,0, 30,60,150,255};
    unsigned char p[16];
    assert(!LumaFilter(p,15,2,2,0,15));
    assert(!LumaFilter(p,16,2,2,40,15));
    for(int i=0;i<=8;i++) {
        memcpy(p,original,16);
        assert(LumaFilter(p,16,2,2,i,35));
        assert(memcmp(p,original,16));
        if(i==5) assert(p[0]==p[1] && p[1]==p[2]);
        if(i==7) assert(p[0]==45 && p[1]==205 && p[2]==225 && p[7]==128);
        for(int j=0;j<16;j++) assert(p[j]<=p[j/4*4+3]);
    }
    puts("9 ImageMagick operations passed");
    checkOptions();
    uint8_t table[768];
    for (int i=0;i<768;++i) table[i]=i<256 ? 255-i : i%256;
    memcpy(p,original,16);
    LumaGrade(p,4,table);
    assert(p[0]==45 && p[1]==50 && p[4]==108 && p[7]==128 && p[8]==0);
    const char *commands[] = {"magick -flop -flip","-resize 1x1!","-modulate 110,125,100 -unsharp 0x1","-colorspace gray -contrast-stretch 1%x1%","-morphology Dilate 'Diamond:1'","-channel RGB -negate +channel","-rotate 90","-level 5%,90%,1.2","-fill '#ffc266' -colorize 25%","-sigmoidal-contrast 5x50%","-sepia-tone 80%","-posterize 5",NULL};
    char error[512];
    for(int i=0;commands[i];++i) {
        memcpy(p,original,16);
        size_t w=2,h=2;
        uint8_t *out=LumaRun(p,16,&w,&h,commands[i],error,sizeof(error));
        if (!out) fprintf(stderr,"%s failed: %s\n",commands[i],error);
        assert(out);
        if(i==0) assert(!memcmp(out,original+12,4));
        if(i==1) assert(w==1 && h==1);
        free(out);
    }
    const char *bad[]={"-write path","-blur","-resize 90000x90000!","-read @file","-foo","-rotate '15","-resize abc","-blur 5;ls",NULL};
    size_t w=2,h=2;
    for(int i=0;bad[i];i++) {
        memcpy(p,original,16);
        uint8_t *out=LumaRun(p,16,&w,&h,bad[i],error,sizeof(error));
        if(out) fprintf(stderr,"Unexpected: %s\n",bad[i]);
        assert(!out && *error);
    }
    for (int i=0;i<4;i++) {
        memcpy(p,original,16);
        assert(LumaCImg(p,2,2,i,20));
        assert(p[7]==128 && p[11]==0);
    }
    assert(LumaScale(original,2,2,p,1,1));
    puts("12 command pipelines, 8 rejected inputs, 4 CImg tools and stb resize passed");
}
