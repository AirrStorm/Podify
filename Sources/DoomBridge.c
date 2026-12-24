#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>
#include <unistd.h>
#include "Doom/doomgeneric.h"
#include "Bridge.h"

static unsigned short queue[64];
static _Atomic unsigned int head, tail;

void pod_doom_key(int key, int down) { unsigned int h = head; queue[h % 64] = (unsigned short)((down ? 256 : 0) | (key & 255)); head = h + 1; }
int DG_GetKey(int *pressed, unsigned char *key) {
    if (tail == head) return 0;
    unsigned short k = queue[tail++ % 64];
    *pressed = k >> 8; *key = k & 255;
    return 1;
}
void DG_Init(void) {}
void DG_DrawFrame(void) {}
void DG_SetWindowTitle(const char *title) { (void)title; }
void DG_SleepMs(uint32_t ms) { usleep(ms * 1000); }
uint32_t DG_GetTicksMs(void) { struct timeval t; gettimeofday(&t, 0); return (uint32_t)(t.tv_sec * 1000 + t.tv_usec / 1000); }

void pod_doom_start(const char *wad, const char *folder) {
    static char *argv[4];
    if (argv[0]) return;
    chdir(folder);
    argv[0] = "doom"; argv[1] = "-iwad"; argv[2] = strdup(wad);
    doomgeneric_Create(3, argv);
}
void pod_doom_tick(void) { doomgeneric_Tick(); }
const void *pod_doom_frame(void) { return DG_ScreenBuffer; }
