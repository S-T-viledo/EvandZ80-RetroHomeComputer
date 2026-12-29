#ifndef DINO_GFX
#define DINO_GFX 1
/* Packed GPU syscall argument records. FILL x/width are four-pixel aligned. */
struct Rect { int x; int y; int w; int h; char color; };
struct Glyph { int x; int y; char value; char color; };
struct Rect brush;
struct Glyph glyph;

int rect(int x, int y, int w, int h) {
    brush.x = x;
    brush.y = y;
    brush.w = w;
    brush.h = h;
    int status = gpu_fill(&brush);
    return status;
}

int text(int x, int y, char *label) {
    int i = 0;
    int status = 0;
    glyph.x = x;
    glyph.y = y;
    glyph.color = 73;
    while (label[i] != 0) {
        glyph.value = label[i];
        status = gpu_char(&glyph);
        if (status != 0) { return status; }
        glyph.x = glyph.x + 8;
        i = i + 1;
    }
    return 0;
}

int digits(int x, int value) {
    int place = 1000;
    int i = 0;
    glyph.x = x;
    glyph.y = 40;
    glyph.color = 73;
    while (i < 4) {
        int digit = 0;
        while (value >= place) {
            value = value - place;
            digit = digit + 1;
        }
        glyph.value = 48 + digit;
        int status = gpu_char(&glyph);
        if (status != 0) { return status; }
        if (place == 1000) { place = 100; }
        else {
            if (place == 100) { place = 10; }
            else { place = 1; }
        }
        glyph.x = glyph.x + 8;
        i = i + 1;
    }
    return 0;
}

int dinosaur(void) {
    int top = 344 - game.height;
    brush.color = 73;
    int ignored = rect(100, top, 32, 24);
    ignored = rect(124, top + 20, 12, 4);
    ignored = rect(92, top + 20, 20, 20);
    ignored = rect(80, top + 30, 28, 20);
    ignored = rect(72, top + 26, 12, 16);
    ignored = rect(64, top + 20, 8, 12);
    ignored = rect(104, top + 32, 16, 4);
    ignored = rect(116, top + 32, 4, 10);
    ignored = rect(84, top + 46, 8, 10);
    ignored = rect(100, top + 46, 8, 10);
    if (game.airborne == 0) {
        if (game.state == 1) {
            brush.color = 255;
            if (game.anim < 4) { ignored = rect(84, top + 50, 8, 6); }
            else { ignored = rect(100, top + 50, 8, 6); }
            brush.color = 73;
        }
    }
    ignored = rect(84, top + 54, 12, 2);
    ignored = rect(100, top + 54, 12, 2);
    brush.color = 255;
    ignored = rect(104, top + 4, 4, 4);
    ignored = rect(116, top + 16, 16, 4);
    return 0;
}

int cactus(int x, int h) {
    /* Clip each aligned rectangle to the viewport on entrance/exit. */
    brush.color = 73;
    int ignored = clipped(x, 400 - h, 12, h);
    ignored = clipped(x - 8, 410 - h, 4, 20);
    ignored = clipped(x - 8, 426 - h, 8, 4);
    ignored = clipped(x + 16, 406 - h, 4, 20);
    ignored = clipped(x + 12, 422 - h, 8, 4);
    return 0;
}

/* C80 treats a negative int as >=32768 in ordering expressions. */
int clipped(int x, int y, int w, int h) {
    if (x >= 32767 + 1) {
        w = w + x;
        if (w >= 32767 + 1) { return 0; }
        if (w == 0) { return 0; }
        x = 0;
    }
    if (x >= 640) { return 0; }
    if (x + w > 640) { w = 640 - x; }
    int ignored = rect(x, y, w, h);
    return 0;
}

int draw_scene(void) {
    int status = gpu_clear();
    if (status != 0) { return status; }
    brush.color = 73;
    int ignored = rect(0, 400, 640, 2);
    brush.color = 182;
    int x = 64 - game.ground;
    while (x < 632) {
        ignored = rect(x, 410, 8, 2);
        x = x + 64;
    }
    brush.color = 219;
    /* Cloud coordinates use even pixels; round down to FILL alignment. */
    x = game.cloud;
    if (game.cloud >= 2) {
        int aligned = x;
        while (aligned >= 4) { aligned = aligned - 4; }
        x = x - aligned;
    }
    ignored = rect(x, 236, 48, 4);
    ignored = rect(x + 8, 228, 32, 8);
    ignored = rect(x + 16, 220, 16, 8);
    ignored = dinosaur();
    int height = 36;
    if (game.kind == 1) { height = 52; }
    ignored = cactus(game.obstacle, height);
    if (game.kind == 2) { ignored = cactus(game.obstacle + 24, 44); }

    char label[40];
    label[0]=72; label[1]=73; label[2]=0;
    ignored = text(400, 40, label);
    ignored = digits(432, game.best);
    ignored = digits(552, game.score);
    label[0]=68; label[1]=73; label[2]=78; label[3]=79; label[4]=0;
    ignored = text(32, 40, label);
    label[0]=83; label[1]=80; label[2]=65; label[3]=67; label[4]=69;
    label[5]=47; label[6]=85; label[7]=80; label[8]=61;
    label[9]=74; label[10]=85; label[11]=77; label[12]=80;
    label[13]=32; label[14]=32; label[15]=80; label[16]=61;
    label[17]=80; label[18]=65; label[19]=85; label[20]=83; label[21]=69;
    label[22]=32; label[23]=32; label[24]=81; label[25]=61;
    label[26]=81; label[27]=85; label[28]=73; label[29]=84; label[30]=0;
    ignored = text(196, 448, label);
    if (game.state == 0) {
        label[0]=80; label[1]=82; label[2]=69; label[3]=83; label[4]=83;
        label[5]=32; label[6]=83; label[7]=80; label[8]=65; label[9]=67;
        label[10]=69; label[11]=32; label[12]=84; label[13]=79;
        label[14]=32; label[15]=83; label[16]=84; label[17]=65;
        label[18]=82; label[19]=84; label[20]=0;
        ignored = text(240, 176, label);
    }
    if (game.state == 2) {
        label[0]=71; label[1]=65; label[2]=77; label[3]=69; label[4]=32;
        label[5]=79; label[6]=86; label[7]=69; label[8]=82; label[9]=0;
        ignored = text(284, 160, label);
        label[0]=83; label[1]=80; label[2]=65; label[3]=67; label[4]=69;
        label[5]=32; label[6]=84; label[7]=79; label[8]=32;
        label[9]=82; label[10]=69; label[11]=83; label[12]=84;
        label[13]=65; label[14]=82; label[15]=84; label[16]=0;
        ignored = text(256, 192, label);
    }
    if (game.state == 3) {
        label[0]=80; label[1]=65; label[2]=85; label[3]=83; label[4]=69;
        label[5]=68; label[6]=0;
        ignored = text(296, 176, label);
    }
    status = gpu_flip();
    return status;
}
#endif
