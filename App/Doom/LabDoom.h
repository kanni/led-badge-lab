// The Doom engine as the app sees it. The engine itself is in `engine`, under the GPL.
//
// The engine keeps its state in global variables and cannot be started twice,
// so one game runs for the life of the app. It can be paused and continued.

#ifndef LAB_DOOM_H
#define LAB_DOOM_H

#include <stdint.h>

#define LABDOOM_WIDTH 320
#define LABDOOM_HEIGHT 200

enum {
    LABDOOM_IDLE = 0,    // never started
    LABDOOM_LOADING = 1, // reading the WAD
    LABDOOM_RUNNING = 2,
    LABDOOM_PAUSED = 3,
    LABDOOM_FAILED = 4   // the engine gave up; see labdoom_error. It stays that way.
};

// Keys the buttons of the app send. The values are the engine's own.
enum {
    LABDOOM_KEY_RIGHT = 0xae,
    LABDOOM_KEY_LEFT = 0xac,
    LABDOOM_KEY_UP = 0xad,
    LABDOOM_KEY_DOWN = 0xaf,
    LABDOOM_KEY_STRAFE_LEFT = 0xa0,
    LABDOOM_KEY_STRAFE_RIGHT = 0xa1,
    LABDOOM_KEY_USE = 0xa2,
    LABDOOM_KEY_FIRE = 0xa3,
    LABDOOM_KEY_ESCAPE = 27,
    LABDOOM_KEY_ENTER = 13,
    LABDOOM_KEY_TAB = 9,
    LABDOOM_KEY_RUN = 0x80 + 0x36
};

// Starts the game on its own thread, paused or not. `wad_path` is the game file,
// `data_dir` the folder for settings and saved games, ending with a slash.
// Returns 0, or -1 if a game was started before.
int labdoom_start(const char *wad_path, const char *data_dir);

// Pauses or continues. While paused the game's clock stands still.
void labdoom_set_running(int running);

int labdoom_state(void);

// The engine's last words after LABDOOM_FAILED. Valid until the app ends.
const char *labdoom_error(void);

// A key went down (1) or up (0). Lower case letters and digits are themselves.
void labdoom_key(int pressed, unsigned char key);

// Copies the newest picture to `out`: LABDOOM_WIDTH x LABDOOM_HEIGHT pixels,
// row by row from the top, each 0x00RRGGBB. Returns its number, which goes up
// with every picture, or 0 if there is none yet. Nothing is copied when the
// number is still `have`.
uint32_t labdoom_copy_frame(uint32_t *out, uint32_t have);

// 1, once, after the player chose Quit Game in the game's own menu.
int labdoom_take_quit(void);

#endif
