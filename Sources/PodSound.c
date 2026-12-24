#include <pthread.h>
#include <stdio.h>
#include "Doom/doomtype.h"
#include "Doom/i_sound.h"
#include "Doom/w_wad.h"
#include "Doom/z_zone.h"
#include "Bridge.h"

/* A small mixer for Doom's sound effects */
typedef struct { const unsigned char *data; int length; double at, step; float volume; } Voice;
static Voice voices[16];
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static boolean prefix;
static snddevice_t devices[] = { SNDDEVICE_SB };

static boolean Init(boolean use_prefix) { prefix = use_prefix; return true; }
static void Shutdown(void) {}
static int LumpNum(sfxinfo_t *s) {
    char name[16];
    if (s->link) s = s->link;
    snprintf(name, sizeof name, prefix ? "ds%s" : "%s", s->name);
    return W_CheckNumForName(name);
}
static void Update(void) {}
static void Params(int c, int vol, int sep) { if (c >= 0 && c < 16) voices[c].volume = vol / 127.0f; (void)sep; }
static int Start(sfxinfo_t *s, int c, int vol, int sep) {
    if (c < 0 || c >= 16 || s->lumpnum < 0) return -1;
    const unsigned char *d = W_CacheLumpNum(s->lumpnum, PU_STATIC);
    int size = W_LumpLength(s->lumpnum);
    if (size < 48 || d[0] != 3) return -1;
    int rate = d[2] | (d[3] << 8), length = d[4] | (d[5] << 8) | (d[6] << 16);
    if (length > size - 8) length = size - 8;
    pthread_mutex_lock(&lock);
    voices[c] = (Voice){ d + 24, length - 32, 0, rate / 44100.0, vol / 127.0f };
    pthread_mutex_unlock(&lock);
    (void)sep;
    return c;
}
static void Stop(int c) { if (c >= 0 && c < 16) { pthread_mutex_lock(&lock); voices[c].data = 0; pthread_mutex_unlock(&lock); } }
static boolean Playing(int c) { return c >= 0 && c < 16 && voices[c].data && voices[c].at < voices[c].length; }
static void Precache(sfxinfo_t *s, int n) { (void)s; (void)n; }

sound_module_t pod_sound_module = { .sound_devices = devices, .num_sound_devices = 1, .Init = Init, .Shutdown = Shutdown,
    .GetSfxLumpNum = LumpNum, .Update = Update, .UpdateSoundParams = Params, .StartSound = Start, .StopSound = Stop,
    .SoundIsPlaying = Playing, .CacheSounds = Precache };

void pod_doom_audio(float *out, int count) {
    pthread_mutex_lock(&lock);
    for (int i = 0; i < count; i++) {
        float mix = 0;
        for (int v = 0; v < 16; v++) {
            Voice *s = &voices[v];
            if (s->data && s->at < s->length) { mix += (s->data[(int)s->at] - 128) / 128.0f * s->volume; s->at += s->step; }
        }
        out[i] = mix > 1 ? 1 : mix < -1 ? -1 : mix;
    }
    pthread_mutex_unlock(&lock);
}
