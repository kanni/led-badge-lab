// Runs the Doom engine on a thread of its own and hands its pictures to the app.
// This file gives the engine what a platform has to: time, keys, a place to draw.

#include "LabDoom.h"

#include <pthread.h>
#include <setjmp.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#include "engine/doomgeneric.h"

#define PIXELS (LABDOOM_WIDTH * LABDOOM_HEIGHT)
#define KEY_QUEUE 64

static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t wake = PTHREAD_COND_INITIALIZER;

// All below are guarded by `lock`.
static int state = LABDOOM_IDLE;
static int wants_running;
static int wants_quit;
static char error_text[512];
static uint32_t shown[PIXELS];
static uint32_t shown_number;
static unsigned short keys[KEY_QUEUE];
static unsigned key_write, key_read;
// What is down in the app, so that a pause can let go of everything.
static unsigned char down[256];

// Only the game thread uses these.
static jmp_buf give_up;
static char *wad;
static char *data_dir;
static uint64_t clock_ms;
static uint64_t last_real_ms;

static uint64_t real_ms(void)
{
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (uint64_t)t.tv_sec * 1000 + (uint64_t)t.tv_nsec / 1000000;
}

static void push_key(int pressed, unsigned char key)
{
    unsigned next = (key_write + 1) % KEY_QUEUE;
    if (next == key_read)
        return; // Full. Cannot happen at the pace of fingers.
    keys[key_write] = (unsigned short)((pressed ? 0x100 : 0) | key);
    key_write = next;
}

// MARK: What the engine calls

void DG_Init(void)
{
}

void DG_DrawFrame(void)
{
    pthread_mutex_lock(&lock);
    memcpy(shown, DG_ScreenBuffer, sizeof(shown));
    shown_number++;
    if (shown_number == 0)
        shown_number = 1;
    pthread_mutex_unlock(&lock);
}

void DG_SleepMs(uint32_t ms)
{
    usleep(ms * 1000);
}

// The game's clock: it only runs while the game does, and never jumps.
uint32_t DG_GetTicksMs(void)
{
    uint64_t now = real_ms();
    uint64_t step = now - last_real_ms;
    last_real_ms = now;
    clock_ms += step > 250 ? 250 : step;
    return (uint32_t)clock_ms + 1000; // The engine takes 0 for "not set".
}

int DG_GetKey(int *pressed, unsigned char *key)
{
    int found = 0;
    pthread_mutex_lock(&lock);
    if (key_read != key_write) {
        *pressed = keys[key_read] >> 8;
        *key = keys[key_read] & 0xff;
        key_read = (key_read + 1) % KEY_QUEUE;
        found = 1;
    }
    pthread_mutex_unlock(&lock);
    return found;
}

void DG_SetWindowTitle(const char *title)
{
    (void)title;
}

void DG_Quit(void)
{
    pthread_mutex_lock(&lock);
    wants_quit = 1;
    pthread_mutex_unlock(&lock);
}

void DG_Fatal(const char *message)
{
    pthread_mutex_lock(&lock);
    snprintf(error_text, sizeof(error_text), "%s", message);
    pthread_mutex_unlock(&lock);
    longjmp(give_up, 1);
}

const char *DG_ConfigDir(void)
{
    return data_dir;
}

// MARK: The game thread

// Waits while the app wants a pause. Returns at once otherwise.
static void wait_if_paused(void)
{
    pthread_mutex_lock(&lock);
    if (!wants_running) {
        state = LABDOOM_PAUSED;
        while (!wants_running)
            pthread_cond_wait(&wake, &lock);
        last_real_ms = real_ms();
    }
    state = LABDOOM_RUNNING;
    pthread_mutex_unlock(&lock);
}

static void *game(void *unused)
{
    (void)unused;
    static char *arguments[] = { "doom", "-iwad", NULL, "-mb", "32", NULL };
    arguments[2] = wad;

    if (setjmp(give_up)) {
        pthread_mutex_lock(&lock);
        state = LABDOOM_FAILED;
        pthread_mutex_unlock(&lock);
        return NULL;
    }
    last_real_ms = real_ms();
    doomgeneric_Create(5, arguments);
    for (;;) {
        wait_if_paused();
        uint64_t before = real_ms();
        doomgeneric_Tick();
        // The game counts 35 steps a second. Drawing more often only warms the phone.
        uint64_t took = real_ms() - before;
        if (took < 25)
            usleep((useconds_t)(25 - took) * 1000);
    }
    return NULL;
}

// MARK: What the app calls

int labdoom_start(const char *wad_path, const char *dir)
{
    pthread_mutex_lock(&lock);
    if (state != LABDOOM_IDLE) {
        pthread_mutex_unlock(&lock);
        return -1;
    }
    state = LABDOOM_LOADING;
    wants_running = 1;
    pthread_mutex_unlock(&lock);

    wad = strdup(wad_path);
    data_dir = strdup(dir);

    pthread_attr_t attributes;
    pthread_attr_init(&attributes);
    // The engine walks its level tree by calling itself, deeper than a small stack allows.
    pthread_attr_setstacksize(&attributes, 8 << 20);
    pthread_attr_setdetachstate(&attributes, PTHREAD_CREATE_DETACHED);
    pthread_t thread;
    int result = pthread_create(&thread, &attributes, game, NULL);
    pthread_attr_destroy(&attributes);
    if (result != 0) {
        pthread_mutex_lock(&lock);
        state = LABDOOM_FAILED;
        snprintf(error_text, sizeof(error_text), "The game could not be started.");
        pthread_mutex_unlock(&lock);
    }
    return 0;
}

void labdoom_set_running(int running)
{
    pthread_mutex_lock(&lock);
    if (!running) {
        // Let go of every key, or the player walks on after the pause.
        for (int key = 0; key < 256; key++) {
            if (down[key]) {
                down[key] = 0;
                push_key(0, (unsigned char)key);
            }
        }
    }
    wants_running = running;
    pthread_cond_broadcast(&wake);
    pthread_mutex_unlock(&lock);
}

int labdoom_state(void)
{
    pthread_mutex_lock(&lock);
    int now = state;
    pthread_mutex_unlock(&lock);
    return now;
}

const char *labdoom_error(void)
{
    return error_text;
}

void labdoom_key(int pressed, unsigned char key)
{
    pthread_mutex_lock(&lock);
    if ((down[key] != 0) != (pressed != 0)) {
        down[key] = pressed != 0;
        push_key(pressed, key);
    }
    pthread_mutex_unlock(&lock);
}

uint32_t labdoom_copy_frame(uint32_t *out, uint32_t have)
{
    pthread_mutex_lock(&lock);
    uint32_t number = shown_number;
    if (number != 0 && number != have)
        memcpy(out, shown, sizeof(shown));
    pthread_mutex_unlock(&lock);
    return number;
}

int labdoom_take_quit(void)
{
    pthread_mutex_lock(&lock);
    int wanted = wants_quit;
    wants_quit = 0;
    pthread_mutex_unlock(&lock);
    return wanted;
}
