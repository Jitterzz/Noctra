/* A pretend PS5 with a pretend Black Ops III, to try the loader on a PC.
 *
 * It keeps a clock of its own, so a whole evening takes a second, and it is strict where the real
 * game is: when a menu, Multiplayer or Campaign loads its scripts and finds a Zombies menu in the
 * list, that counts as a crash. So does reading memory that must not be read.
 * SPDX-License-Identifier: GPL-3.0-or-later */
#include "../loader/game.h"
#include "../loader/ps5.h"

#include <setjmp.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int loader_main(void);
extern const uint8_t menu_script[], menu_script_end[];

enum { ROWS = 700, FIRST = 90, LISTED = 115 };
#define DATA  (0x5000000ull)                    /* counted from the base */
#define DATA_SIZE 0x200000ull
#define HOME  0x900000000ull
#define HOME_SIZE 0x400000ull
#define AWAY  0x940000000ull
#define AWAY_SIZE 0x400000ull

static struct {
    int      pid, pieces, busy;
    bool     closed_names, strange, no_pause;
    uint64_t base, own, block[8];
    const char *version;
    uint32_t mode;
    uint8_t *data, *home, *away, *blocks[8];
    int      block_count, calls;
    bool     ours_loaded;
} G;
static int g_time, g_next, g_said, g_pauses, g_places, g_bad;
static char g_told[64][200];
static const char *g_name;
static jmp_buf g_end;
typedef struct { int at; void (*what)(int); int arg; } event;
static const event *g_events;
static int g_newer;

static void bad(const char *format, ...)
{
    va_list v;
    va_start(v, format);
    printf("  WRONG in \"%s\" at %d s: ", g_name, g_time / 1000);
    vprintf(format, v);
    printf("\n");
    va_end(v);
    g_bad++;
    longjmp(g_end, 2);
}

/* ------------------------------------------------------------------ the game */

static uint64_t row_at(int i) { return G.base + ROW_AT + (uint64_t)((int64_t)(i - FIRST) * ROW_SIZE); }
static row *row_of(int i) { return (row *)(G.data + (row_at(i) - G.base - DATA)); }

static uint32_t number(const char *t) { uint32_t h = 0x4B9ACE2F; for (; *t; t++) h = (h ^ (uint8_t)*t) * 0x1000193; return h * 0x1000193; }

static void add_script(int i, const char *name, bool away)
{
    uint8_t *heap = away ? G.away : G.home;
    const uint64_t at = (away ? AWAY : HOME) + 0x1000 + (uint64_t)i * 0x800, behind = (at + strlen(name) + 1 + 7) & ~7ull;
    memset(heap + 0x1000 + i * 0x800, 0, 0x800);
    strcpy((char *)heap + 0x1000 + i * 0x800, name);
    uint8_t *s = heap + (behind - (away ? AWAY : HOME));
    const uint64_t magic = SCRIPT_MAGIC;
    memcpy(s, &magic, 8);
    *row_of(i) = (row){ at, 464, behind };
    if (i != FIRST) return;
    const uint32_t crc = 0xa83517e7, where = 0xee, functions = 0x17c, space = number(G.strange ? "somebody_elses" : "duplicate_render");
    const uint16_t two = 2;
    memcpy(s + 8, &crc, 4); memcpy(s + 0x34, &where, 4); memcpy(s + 0x20, &functions, 4); memcpy(s + 0x3a, &two, 2);
    strcpy((char *)s + where, SCRIPT_NAME);
    memcpy(s + functions + 12, &space, 4); memcpy(s + functions + 32, &space, 4);
    G.own = behind;
}

static void clear_rows(int from)                /* free rows point at each other */
{
    for (int i = from; i < ROWS; i++) *row_of(i) = (row){ row_at(i + 1), 0, 0 };
}

/* The game loads its scripts: whatever the list leads to gets linked. */
static void load_scripts(bool zombies_map)
{
    const uint64_t to = row_of(FIRST)->script;
    if (to == G.own) return;
    for (int b = 0; b < G.block_count; b++) {
        if (to != G.block[b]) continue;
        if (!zombies_map) bad("the game loaded the Zombies menu outside of a Zombies match and crashed");
        if (memcmp(G.blocks[b] + 12, menu_script + 12, (size_t)(menu_script_end - menu_script) - 12)) bad("the menu wasn't fresh when it was loaded");
        if (memcmp(G.blocks[b] + 8, "\xe7\x17\x35\xa8", 4)) bad("the menu has the wrong checksum");
        uint32_t table, spot; uint16_t count, uses;
        memcpy(&table, menu_script + 0x24, 4); memcpy(&count, menu_script + 0x3c, 2);
        for (uint32_t i = 0, here = table; i < count; i++, here += 12 + 4u * uses) {
            memcpy(&uses, menu_script + here + 8, 2);
            for (int u = 0; u < uses; u++) { memcpy(&spot, menu_script + here + 12 + 4 * u, 4); memset(G.blocks[b] + ((spot + 2 + 7) & ~7u), 0x77, 8); }
        }
        G.ours_loaded = true;
        return;
    }
    bad("the list leads to 0x%llx, where there is nothing", (unsigned long long)to);
}

static void menus(int unused)
{
    char name[80];
    (void)unused;
    for (int i = 0; i < LISTED; i++) {
        snprintf(name, sizeof(name), "scripts/shared/something_%d.gsc", i);
        if (i != FIRST) add_script(i, i == 3 ? LOBBY_NAME : name, false);
    }
    clear_rows(LISTED);
    G.pieces = 9300;
    G.busy = 0;
}

static void open_game(int pid)
{
    G.pid = pid; G.base = 0x400000ull + (uint64_t)pid * 0x4000; G.mode = 0xF; G.block_count = 0; G.ours_loaded = false;
    clear_rows(0); G.pieces = 4000; G.busy = 400;
}
static void main_menu(int unused) { add_script(FIRST, SCRIPT_NAME, false); menus(unused); load_scripts(false); G.mode = 0xF; }
static void pick_mode(int mode) { G.mode = (uint32_t)mode; if (mode) load_scripts(false); }
static void start_match(int unused)
{
    char name[80];
    (void)unused;
    for (int i = 0; i < 400; i++) {
        snprintf(name, sizeof(name), "scripts/zm/_zm_part_%d.gsc", i);
        add_script(i < FIRST ? i : i + 1, i == 7 ? MATCH_NAME : name, true);
    }
    G.pieces = 20000; G.busy = 900; G.ours_loaded = false;
    load_scripts(true);
}
static void match_runs(int unused) { (void)unused; G.pieces = 36600; G.busy = 6; }
static void leave_match(int unused) { G.pieces = 15000; G.busy = 700; load_scripts(false); menus(unused); }
static void close_game(int unused) { (void)unused; G.pid = 0; }
static void newer(int unused) { (void)unused; g_newer = 1; }
static void needs_menu(int yes) { if (G.ours_loaded != (yes != 0)) bad(yes ? "this match runs without the menu" : "this match has a menu, and shouldn't"); }
static void needs_message(int which)
{
    static const char *const texts[] = { "The menu is in", "Ready. Hold L2", "nothing was changed", "Open Black Ops III", "can't get the menu" };
    for (int i = 0; i < g_said; i++) if (strstr(g_told[i], texts[which])) return;
    bad("the message \"%s\" never came", texts[which]);
}
static void needs_untouched(int unused) { (void)unused; if (g_places || G.calls) bad("the game was changed"); }
static void needs_own(int unused) { (void)unused; if (row_of(FIRST)->script != G.own) bad("the list doesn't lead to the game's own script"); }
static void an_older_menu(int unused)           /* as left behind by a Noctra that was sent before */
{
    const size_t size = (size_t)(menu_script_end - menu_script);
    (void)unused;
    free(G.blocks[0]); G.blocks[0] = malloc(size); memcpy(G.blocks[0], menu_script, size);
    G.block[0] = HOME - 0x10000000ull; G.block_count = 1; row_of(FIRST)->script = G.block[0];
}
static void done(int unused) { (void)unused; longjmp(g_end, 1); }

/* ------------------------------------------------------------------ the console */

void ps5_start(void) { }
void ps5_log(const char *format, ...)
{
    va_list v;
    if (!getenv("SHOW")) return;
    va_start(v, format); printf("  [%5d s] ", g_time / 1000); vprintf(format, v); printf("\n"); va_end(v);
}
void ps5_tell(const char *text) { if (g_said < 64) snprintf(g_told[g_said++], sizeof(g_told[0]), "%s", text); ps5_log("TV: %s", text); }
void ps5_wait(int milliseconds)
{
    const int until = g_time + milliseconds;
    while (g_events[g_next].what && g_events[g_next].at * 1000 <= until) {
        const event *e = &g_events[g_next++];
        if (e->at * 1000 > g_time) g_time = e->at * 1000;
        e->what(e->arg);
    }
    g_time = until;
    if (g_time > 40000 * 1000) bad("this never ends");
}
bool ps5_replaced(void) { return g_newer; }
int  ps5_find_game(char title[17]) { if (G.pid) strcpy(title, "CUSA02290"); return G.pid; }
bool ps5_still_runs(int pid, const char *title) { return pid == G.pid && !strcmp(title, "CUSA02290"); }
bool ps5_game_version(const char *title, char *out, size_t size) { (void)title; snprintf(out, size, "%s", G.version); return true; }

static int by_start(const void *a, const void *b) { const piece *p = a, *q = b; return p->start < q->start ? -1 : p->start > q->start; }
int ps5_pieces(int pid, piece *out, int most, uint64_t *first_code)
{
    int n = 0;
    if (pid != G.pid) return 0;
    *first_code = G.base;
    out[n++] = (piece){ G.base, G.base + 0x4000000, 5, 2 };
    out[n++] = (piece){ G.base + DATA, G.base + DATA + DATA_SIZE, 3, 2 };
    out[n++] = (piece){ G.base + 0xBC00000, G.base + 0xBD00000, 3, 1 };
    out[n++] = (piece){ HOME, HOME + HOME_SIZE, 3, 4 };
    out[n++] = (piece){ AWAY, AWAY + AWAY_SIZE, G.closed_names ? 0x33 : 3, 4 };
    for (int b = 0; b < G.block_count; b++) out[n++] = (piece){ G.block[b], G.block[b] + 0x18000, 3, 1 };
    const int extra = G.pieces + (G.busy ? rand() % G.busy : 0);
    for (int i = 0; n < extra && n < most; i++) out[n++] = (piece){ 0x20000000000ull + (uint64_t)i * 0x8000, 0x20000000000ull + (uint64_t)i * 0x8000 + 0x4000, 0x33, 4 };
    qsort(out, (size_t)n, sizeof(*out), by_start);
    return n;
}

static uint8_t *find(uint64_t at, size_t size)
{
    if (at >= G.base + DATA && at + size <= G.base + DATA + DATA_SIZE) return G.data + (at - G.base - DATA);
    if (at >= G.base + MODE_AT && at + size <= G.base + MODE_AT + 4) return (uint8_t *)&G.mode + (at - G.base - MODE_AT);
    if (at >= HOME && at + size <= HOME + HOME_SIZE) return G.home + (at - HOME);
    if (at >= AWAY && at + size <= AWAY + AWAY_SIZE && !G.closed_names) return G.away + (at - AWAY);
    for (int b = 0; b < G.block_count; b++) if (at >= G.block[b] && at + size <= G.block[b] + (size_t)(menu_script_end - menu_script)) return G.blocks[b] + (at - G.block[b]);
    return NULL;
}
bool ps5_read(int pid, uint64_t at, void *out, size_t size)
{
    if (pid != G.pid) return false;
    const uint8_t *from = find(at, size);
    if (!from) bad("read 0x%llx, which must not be read", (unsigned long long)at);
    memcpy(out, from, size);
    return true;
}
outcome ps5_point(int pid, uint64_t pointer_at, uint64_t from, uint64_t to)
{
    if (pid != G.pid || G.no_pause) return SAME;
    g_pauses++;
    if (pointer_at != row_at(FIRST) + 16) bad("wrote to a wrong place");
    if (row_of(FIRST)->script != from) return SAME;
    row_of(FIRST)->script = to;
    return CHANGED;
}
outcome ps5_place(int pid, uint64_t pointer_at, uint64_t old, const uint8_t *script, size_t size, uint64_t *block)
{
    if (pid != G.pid || G.no_pause) return SAME;
    if (row_of(FIRST)->script != old) return SAME;
    if (old != G.own) bad("the menu took the place of something that isn't the game's own script");
    int b = 0;
    while (b < G.block_count && G.block[b] != *block) b++;
    if (b == G.block_count) {
        if (*block) bad("wrote into memory it never got");
        G.calls++;
        *block = G.block[b] = HOME - 0x10000000ull + (uint64_t)b * 0x40000;
        free(G.blocks[b]); G.blocks[b] = malloc(size); G.block_count++;
    }
    memcpy(G.blocks[b], script, size);
    g_places++;
    return ps5_point(pid, pointer_at, old, *block);
}

/* ------------------------------------------------------------------ evenings */

#define PLAY(n) const event n[]
PLAY(normal) = { {0,open_game,0},{8,open_game,50},{60,main_menu,0},{90,pick_mode,0},{118,needs_message,0},{120,start_match,0},{150,match_runs,0},{210,needs_message,1},{211,needs_own,0},{212,needs_menu,1},
    {900,leave_match,0},{960,start_match,0},{990,match_runs,0},{1100,needs_own,0},{1101,needs_menu,1},{2000,leave_match,0},{2050,start_match,0},{2080,match_runs,0},{2200,needs_menu,1},{2201,needs_own,0},{2300,close_game,0},
    {2400,open_game,51},{2460,main_menu,0},{2480,pick_mode,0},{2520,start_match,0},{2550,match_runs,0},{2700,needs_menu,1},{2701,needs_own,0},{2710,done,0},{0,0,0} };
PLAY(wrong) = { {5,open_game,50},{60,main_menu,0},{90,pick_mode,0},{300,needs_message,2},{301,needs_untouched,0},{310,done,0},{0,0,0} };
PLAY(online) = { {5,open_game,50},{60,main_menu,0},{90,pick_mode,0},{120,needs_message,0},{121,needs_menu,0},{140,(void (*)(int))0,0},{0,0,0} };
static void to_multiplayer(int late) { G.mode = 1; if (late) load_scripts(false); }
PLAY(multiplayer) = { {5,open_game,50},{60,main_menu,0},{90,pick_mode,0},{120,needs_message,0},{140,to_multiplayer,0},{146,to_multiplayer,1},{147,needs_own,0},{160,done,0},{0,0,0} };
PLAY(only_multiplayer) = { {5,open_game,50},{60,main_menu,0},{90,pick_mode,1},{400,needs_untouched,0},{401,done,0},{0,0,0} };
PLAY(older) = { {5,open_game,50},{60,main_menu,0},{61,an_older_menu,0},{90,pick_mode,0},{130,needs_message,0},{140,start_match,0},{160,match_runs,0},{300,needs_menu,1},{301,needs_own,0},{310,leave_match,0},{320,done,0},{0,0,0} };
PLAY(strange) = { {5,open_game,50},{60,main_menu,0},{90,pick_mode,0},{300,needs_untouched,0},{301,needs_message,4},{310,done,0},{0,0,0} };
PLAY(in_match) = { {1,open_game,50},{1,main_menu,0},{1,pick_mode,0},{1,start_match,0},{1,match_runs,0},{100,needs_untouched,0},{101,needs_menu,0},{200,leave_match,0},{240,start_match,0},{260,match_runs,0},{400,needs_menu,1},{401,needs_own,0},{410,done,0},{0,0,0} };
PLAY(too_fast) = { {5,open_game,50},{60,main_menu,0},{61,pick_mode,0},{62,start_match,0},{80,match_runs,0},{300,needs_menu,0},{301,needs_own,0},{400,leave_match,0},{450,start_match,0},{470,match_runs,0},{600,needs_menu,1},{610,done,0},{0,0,0} };
PLAY(replaced) = { {5,open_game,50},{60,main_menu,0},{90,pick_mode,0},{120,needs_message,0},{130,newer,0},{0,0,0} };

static int play(const char *name, const event *events, const char *version, bool closed_names, bool is_strange, bool no_pause)
{
    memset(g_told, 0, sizeof(g_told));
    g_time = g_next = g_said = g_pauses = g_places = g_newer = 0;
    g_name = name; g_events = events;
    G.pid = 0; G.version = version; G.closed_names = closed_names; G.strange = is_strange; G.no_pause = no_pause; G.calls = 0; G.ours_loaded = false;
    const int bad_before = g_bad, how = setjmp(g_end);
    if (!how) loader_main();
    printf("%-58s %s  (%d s, paused %d times, memory asked %d times)\n", name, g_bad == bad_before ? "fine" : "WRONG", g_time / 1000, g_pauses, G.calls);
    return 0;
}

int main(void)
{
    G.data = calloc(1, DATA_SIZE); G.home = calloc(1, HOME_SIZE); G.away = calloc(1, AWAY_SIZE);
    (void)online;
    play("three matches, close the game, open it, one more", normal, "01.33", false, false, false);
    play("the same, but match scripts can't be read", normal, "01.33", true, false, false);
    play("another version of the game", wrong, "01.26", false, false, false);
    play("into the Zombies lobby, then over to Multiplayer", multiplayer, "01.33", false, false, false);
    play("only Multiplayer", only_multiplayer, "01.33", false, false, false);
    play("a menu from an earlier Noctra is still in", older, "01.33", false, false, false);
    play("somebody else's script is in that place", strange, "01.33", false, true, false);
    play("sent in the middle of a match", in_match, "01.33", false, false, false);
    play("the match is started before the menu is in", too_fast, "01.33", false, false, false);
    play("a newer Noctra is sent", replaced, "01.33", false, false, false);
    play("the console doesn't allow pausing the game", strange, "01.33", false, false, true);
    printf(g_bad ? "%d WRONG\n" : "all fine\n", g_bad);
    return g_bad != 0;
}
