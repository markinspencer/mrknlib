#include "raylib.h"
#include "external/pep.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define PEP_MODELS 3
#define STYLES 5

static unsigned char *read_file(const char *path, int *size)
{
    unsigned char *bytes = LoadFileData(path, size);
    if (!bytes) { printf("FAIL cannot read %s\n", path); exit(1); }
    return bytes;
}

static void print_hex(FILE *file, const void *data, unsigned int size)
{
    fputc('"', file);
    for (unsigned int i = 0; i < size; i++) fprintf(file, "%02x", ((const unsigned char *)data)[i]);
    fputc('"', file);
}

static unsigned int color_index(int style, int x, int y, int count)
{
    switch (style)
    {
        case 0: return (x*x + y*y)/9%count;
        case 1: return (x/3 + y/2)%count;
        case 2: return ((x*7919 + y*104729)*2654435761u >> 19)%count;
        case 3: return (x + y)%2 ? 0 : (x/5)%count;
        case 4: return (y%4 == 1 || x%6 == 2) ? 1%count : 0;
        default: return x + 16*y;
    }
}

static int write_pep(FILE *file, const char *name, int width, int height, int count, int style, int order, int bits, int wanted)
{
    unsigned int *colors = malloc(4*width*height), size = 0;
    for (int y = 0; y < height; y++) for (int x = 0; x < width; x++)
    {
        unsigned int index = color_index(style, x, y, count);
        unsigned int color = count == 2 ? (index ? 0xffffffff : 0xff000000) : index*0x01351b2f + 0x40302010;
        colors[y*width + x] = count == 256 ? color | 0xff000000 : color;
    }
    if (count == 2) colors[0] = 0xff000000;
    pep packed = pep_compress(colors, width, height, order, bits);
    unsigned char *bytes = pep_serialize(&packed, &size);
    pep opened = pep_deserialize(bytes, size);
    unsigned int *pixels = pep_decompress(&opened, pep_rgba, 0, 0);
    int model = packed.model;
    if (wanted < 0 || model == wanted)
    {
        fprintf(file, "    (\"%s\", %d, %d, ", name, width, height);
        print_hex(file, bytes, size);
        fprintf(file, ",\n     ");
        print_hex(file, pixels, 4*width*height);
        fprintf(file, "),\n");
    }
    free(colors); free(bytes); free(pixels); pep_free(&packed); pep_free(&opened);
    return model;
}

static void write_every_model(FILE *file)
{
    for (int wanted = 0; wanted < PEP_MODELS; wanted++)
    {
        int found = 0;
        for (int count = 3; count < 40 && !found; count++) for (int style = 0; style < STYLES && !found; style++)
            for (int edge = 5; edge < 25 && !found; edge += 4)
                found = write_pep(file, TextFormat("model %d", wanted), edge + 4, edge, count, style, pep_rgba, pep_8bit, wanted) == wanted;
        if (!found) printf("No picture used model %d\n", wanted);
    }
}

static void write_ktx(FILE *file, const char *name, int width, int height, int format)
{
    const char *path = "raylib_files.ktx";
    int size = GetPixelDataSize(width, height, format);
    unsigned char *pixels = malloc(size);
    for (int i = 0; i < size; i++) pixels[i] = (unsigned char)(i*37 + 11);
    Image image = { pixels, width, height, 1, format };
    if (!ExportImage(image, path)) { printf("FAIL raylib did not write %s\n", name); exit(1); }
    int written = 0;
    unsigned char *bytes = read_file(path, &written);
    fprintf(file, "    (\"%s\", %d, %d, %d, ", name, width, height, format);
    print_hex(file, bytes, written);
    fprintf(file, ",\n     ");
    print_hex(file, pixels, size);
    fprintf(file, "),\n");
    UnloadFileData(bytes);
    remove(path);
    free(pixels);
}

static void write_samples(const char *path)
{
    FILE *file = fopen(path, "wb");
    if (!file) { printf("FAIL cannot write %s\n", path); exit(1); }
    fprintf(file, "PEP = [\n");
    write_pep(file, "one pixel", 1, 1, 1, 0, pep_rgba, pep_8bit, -1);
    write_pep(file, "black and white", 16, 9, 2, 0, pep_rgba, pep_8bit, -1);
    write_pep(file, "256 colors", 16, 16, 256, 5, pep_rgba, pep_8bit, -1);
    write_pep(file, "wide", 257, 2, 7, 1, pep_rgba, pep_8bit, -1);
    write_pep(file, "bgra", 9, 5, 5, 0, pep_bgra, pep_8bit, -1);
    write_pep(file, "abgr", 9, 5, 5, 0, pep_abgr, pep_8bit, -1);
    write_pep(file, "argb", 9, 5, 5, 0, pep_argb, pep_8bit, -1);
    write_pep(file, "1 bit per channel", 9, 5, 5, 0, pep_rgba, pep_1bit, -1);
    write_pep(file, "2 bits per channel", 9, 5, 5, 0, pep_rgba, pep_2bit, -1);
    write_pep(file, "4 bits per channel", 9, 5, 5, 0, pep_rgba, pep_4bit, -1);
    write_every_model(file);
    fprintf(file, "]\n\nKTX = [\n");
    write_ktx(file, "565", 5, 3, PIXELFORMAT_UNCOMPRESSED_R5G6B5);
    write_ktx(file, "rgba", 5, 3, PIXELFORMAT_UNCOMPRESSED_R8G8B8A8);
    write_ktx(file, "dxt5", 8, 4, PIXELFORMAT_COMPRESSED_DXT5_RGBA);
    write_ktx(file, "etc2", 8, 4, PIXELFORMAT_COMPRESSED_ETC2_RGB);
    fprintf(file, "]\n");
    fclose(file);
}

static void compare_samples(const char *folder)
{
    int number, format, width, height, levels, same = 0, count = 0;
    char type[16], name[128];
    FILE *index = fopen(TextFormat("%s/index.txt", folder), "r");
    if (!index) { printf("FAIL %s has no index.txt\n", folder); exit(1); }
    while (fscanf(index, "%d %15s %d %d %d %d %127[^\n]", &number, type, &format, &width, &height, &levels, name) == 7)
    {
        if (!strcmp(type, "pep")) continue;
        int size = 0, expected_size = 0;
        unsigned char *bytes = read_file(TextFormat("%s/%d.%s", folder, number, type), &size);
        unsigned char *expected = read_file(TextFormat("%s/%d.pixels", folder, number), &expected_size);
        Image image = LoadImageFromMemory(TextFormat(".%s", type), bytes, size);
        int first_level = GetPixelDataSize(width, height, format);
        const char *difference = NULL;
        if (!image.data) difference = "nothing";
        else if (image.format != format) difference = TextFormat("format %d instead of %d", image.format, format);
        else if (image.width != width || image.height != height) difference = TextFormat("%d by %d pixels instead of %d by %d", image.width, image.height, width, height);
        else if (memcmp(image.data, expected, first_level)) difference = "other pixels";
        else if (image.mipmaps != levels) difference = TextFormat("%d levels instead of %d", image.mipmaps, levels);
        if (difference) printf("%s: raylib gives %s\n", name, difference);
        else same++;
        count++;
        UnloadImage(image); UnloadFileData(bytes); UnloadFileData(expected);
    }
    fclose(index);
    printf("raylib reads %d of %d files alike\n", same, count);
}

int main(int count, char **arguments)
{
    if (count != 3) { printf("usage: raylib_files write FILE.py | compare FOLDER\n"); return 1; }
    setvbuf(stdout, NULL, _IONBF, 0);
    SetTraceLogLevel(LOG_ERROR);
    SetConfigFlags(FLAG_WINDOW_HIDDEN);
    InitWindow(64, 64, "raylib files");
    if (!strcmp(arguments[1], "write")) write_samples(arguments[2]);
    else compare_samples(arguments[2]);
    CloseWindow();
    return 0;
}
