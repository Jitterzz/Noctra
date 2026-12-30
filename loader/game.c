/* Looks at the running game. Only reads.
 *
 * Copyright (C) 2026 Jitterzz. Based on XS-BO3-Zombies-PS5, Copyright (C) 2026 XyraLScripts:
 * the rules for what may be read, and how a row of the list is told from other data, are theirs,
 * and were worked out on a real console.
 * SPDX-License-Identifier: GPL-3.0-or-later */
#include "game.h"

#include <string.h>

#define MAX_PIECES   65536
#define ROWS_EACH_WAY 2048
#define ROWS_AT_ONCE 32
#define CALM         32                     /* pieces that may come and go in three seconds */

#define CAN_READ     0x01
#define CAN_RUN      0x04
#define GRAPHICS     0x30
#define GRAPHICS_FROM 0x80000000000ull      /* graphics memory on the PS5 starts here */
#define REACH        0x800000000ull         /* scripts are never further than this from the first ones */

static piece g_pieces[MAX_PIECES], g_before[MAX_PIECES];

/* ------------------------------------------------------------------ what may be read */

static const piece *piece_at(const game *g, uint64_t at)
{
    int low = 0, high = g->piece_count;
    while (low < high) {                    /* the first piece that ends after `at` */
        const int middle = low + (high - low) / 2;
        if (g->pieces[middle].end <= at) low = middle + 1; else high = middle;
    }
    return low < g->piece_count && g->pieces[low].start <= at ? &g->pieces[low] : NULL;
}

/* The PS5 lists the memory with the game's scripts as a device (4), although it is ordinary
 * memory and reads fine. */
static bool holds_scripts(const piece *p)
{
    return p && p->access == 3 && p->kind == 4 && p->end <= GRAPHICS_FROM;
}

const char *game_not_safe(const game *g, uint64_t at, size_t size)
{
    if (size == 0 || at < 0x10000 || at + size < at) return "not an address";
    if (at + size > GRAPHICS_FROM) return "graphics memory";

    for (uint64_t here = at; here < at + size;) {
        const piece *p = piece_at(g, here);
        if (!p) return "not in the memory list";

        /* a piece like the one with the first scripts, and close to it */
        const bool scripts = g->home && holds_scripts(p) && p->start >= g->home->start && p->end <= g->home->start + REACH;
        if (!scripts) {
            if (p->access & GRAPHICS) return "shared with the graphics chip";
            if (p->access & CAN_RUN) return "code";
            if (!(p->access & CAN_READ)) return "not readable";
            if (p->kind < 1 || p->kind > 3) return "not ordinary memory";      /* 1 plain, 2 file, 3 swap */
        }
        here = p->end;
    }
    return NULL;
}

/* Reads twice into differently filled memory. It only counts when both agree, because a read
 * that was refused can still say it worked, and copy nothing. */
static bool read_twice(const game *g, uint64_t at, void *out, size_t size)
{
    uint8_t again[256], *to = out;
    for (size_t done = 0; done < size;) {
        const size_t n = size - done < sizeof(again) ? size - done : sizeof(again);
        memset(to + done, 0xA5, n);
        memset(again, 0x5A, n);
        if (!ps5_read(g->pid, at + done, to + done, n) || !ps5_read(g->pid, at + done, again, n)) return false;
        if (memcmp(to + done, again, n) != 0) return false;
        done += n;
    }
    return true;
}

static bool read_safe(const game *g, uint64_t at, void *out, size_t size)
{
    return !game_not_safe(g, at, size) && read_twice(g, at, out, size);
}

/* A text that ends within `size`, in plain letters. */
static bool read_text(const game *g, uint64_t at, char *out, size_t size)
{
    size_t got = 0;
    while (got + 1 < size) {
        size_t n = 64 - (at + got) % 64;    /* small steps, so the end of a piece is no problem */
        if (n > size - 1 - got) n = size - 1 - got;
        if (!read_safe(g, at + got, out + got, n)) return false;
        for (size_t i = 0; i < n; i++, got++) {
            if (out[got] == '\0') return got > 0;
            if (out[got] < 0x20 || out[got] > 0x7e) return false;
        }
    }
    return false;
}

/* ------------------------------------------------------------------ the game */

static int apart(int a, int b) { return a > b ? a - b : b - a; }

bool game_refresh(game *g)
{
    uint64_t base = 0;
    const uint64_t home = g->home ? g->home->start : 0;
    const int count = ps5_pieces(g->pid, g_pieces, MAX_PIECES, &base);
    g->pieces = g_pieces;
    g->home = NULL;
    g->piece_count = count > 0 ? count : 0;
    if (count <= 0 || !base || (g->base && base != g->base)) return false;
    g->base = base;
    if (home) {
        const piece *p = piece_at(g, home);
        g->home = holds_scripts(p) ? p : NULL;
    }
    return true;
}

bool game_is_calm(game *g)
{
    uint64_t before = 0;
    const int first = ps5_pieces(g->pid, g_before, MAX_PIECES, &before);
    if (first <= 0 || !before) return false;
    ps5_wait(3000);
    if (!game_refresh(g) || g->base != before) return false;
    return apart(first, g->piece_count) <= CALM;
}

int game_mode(const game *g)
{
    uint32_t word;
    if (!read_safe(g, g->base + MODE_AT, &word, sizeof(word))) return -1;
    return (int)(word & 0xF);
}

static bool same_name(const char *a, const char *b)
{
    for (; *a && *b; a++, b++) {
        char c = *a;
        if (c == '\\') c = '/';
        if (c >= 'A' && c <= 'Z') c = (char)(c + 32);
        if (c != *b) return false;
    }
    return *a == *b;
}

const char *game_find_script(game *g, row *r)
{
    char name[96];
    if (!read_safe(g, g->base + ROW_AT, r, sizeof(*r))) return "the list of scripts can't be read";
    if (!r->name || !r->script || r->size < 0x48 || r->size > OWN_MAX) return "the list of scripts isn't filled in";

    const piece *p = piece_at(g, r->name);
    if (holds_scripts(p)) g->home = p;
    if (!read_text(g, r->name, name, sizeof(name))) return "the script has no readable name";
    if (!same_name(name, SCRIPT_NAME)) return "another script is in that place";
    return NULL;
}

void game_list(game *g, list_view *v)
{
    static row rows[ROWS_AT_ONCE];
    char name[96];
    memset(v, 0, sizeof(*v));

    for (int way = -1; way <= 1; way += 2) {
        for (int at = way < 0 ? 1 : 0; at < ROWS_EACH_WAY; at += ROWS_AT_ONCE) {
            const uint64_t middle = g->base + ROW_AT, step = (uint64_t)at * ROW_SIZE;
            const uint64_t from = way > 0 ? middle + step : middle - step - (ROWS_AT_ONCE - 1) * ROW_SIZE;
            if (!read_safe(g, from, rows, sizeof(rows))) break;

            for (int i = 0; i < ROWS_AT_ONCE; i++) {
                const row *r = &rows[i];
                /* every script stands right behind its name, nothing else in the list's
                 * neighborhood looks like that */
                if (r->size < 0x40 || r->size > 0x2000000 || !r->name || r->script <= r->name || r->script - r->name > 256 || r->script % 8) continue;
                const uint64_t here = from + (uint64_t)i * ROW_SIZE;
                if (game_not_safe(g, r->name, 8)) {
                    v->closed++;
                    if (!v->match) { v->match_at = here; v->match_row = *r; }
                    continue;
                }
                if (!read_text(g, r->name, name, sizeof(name)) || strncmp(name, "scripts", 7) != 0) continue;

                v->scripts++;
                if (same_name(name, LOBBY_NAME)) v->lobby = true;
                if (same_name(name, MATCH_NAME)) { v->match = true; v->match_at = here; v->match_row = *r; }
                if (strlen(name) > 11 && (name[10] == '/' || name[10] == '\\')) {
                    v->zombies += name[8] == 'z' && name[9] == 'm';
                    v->multiplayer += name[8] == 'm' && name[9] == 'p';
                    v->campaign += name[8] == 'c' && name[9] == 'p';
                }
            }
        }
    }
}

place game_where(const list_view *v)
{
    if (v->match || v->closed >= 100) return IN_MATCH;
    if (v->lobby) return IN_LOBBY;
    /* in case the lobby's script has another name here: only shared scripts means the menus */
    if (v->scripts >= 50 && !v->zombies && !v->multiplayer && !v->campaign) return IN_LOBBY;
    return ELSEWHERE;
}

/* ------------------------------------------------------------------ scripts */

static uint16_t u16(const uint8_t *p) { uint16_t v; memcpy(&v, p, 2); return v; }
static uint32_t u32(const uint8_t *p) { uint32_t v; memcpy(&v, p, 4); return v; }

/* The game knows functions by a number made from their name. */
static uint32_t name_number(const char *text)
{
    uint32_t h = 0x4B9ACE2F;
    for (; *text; text++) h = (h ^ (uint8_t)*text) * 0x1000193;
    return h * 0x1000193;
}

bool game_own_script(const game *g, uint64_t at, uint64_t size, uint32_t *checksum)
{
    static uint8_t s[OWN_MAX];
    uint64_t magic;
    if (size < 0x48 || size > sizeof(s) || !read_safe(g, at, s, size)) return false;
    memcpy(&magic, s, 8);
    if (magic != SCRIPT_MAGIC) return false;

    const uint32_t name = u32(s + 0x34), functions = u32(s + 0x20), count = u16(s + 0x3A);
    if (name >= size || !memchr(s + name, 0, size - name) || !same_name((const char *)s + name, SCRIPT_NAME)) return false;

    /* It has two functions, one that registers it and one that does nothing. A menu has
     * hundreds, in a namespace of its own. */
    if (count != 2 || functions > size || size - functions < 2 * 20) return false;
    const uint32_t space = name_number("duplicate_render");
    if (u32(s + functions + 12) != space || u32(s + functions + 20 + 12) != space) return false;

    *checksum = u32(s + 8);
    return true;
}

uint64_t game_script_behind_name(const game *g, const row *r)
{
    uint32_t checksum;
    for (uint64_t at = (r->name + sizeof(SCRIPT_NAME) + 7) & ~7ull; at < r->name + 256; at += 8)
        if (game_own_script(g, at, r->size, &checksum)) return at;
    return 0;
}

bool game_has_linked(const game *g, uint64_t at, const uint8_t *image, size_t size)
{
    const uint32_t table = u32(image + 0x24), count = u16(image + 0x3C);
    const uint32_t step = count > 16 ? count / 16 : 1;
    int looked = 0, written = 0;

    /* The list of called functions: two numbers, how many places, two bytes, then the places. */
    for (uint32_t i = 0, here = table; i < count && here + 12 <= size; i++) {
        const uint32_t uses = u16(image + here + 8);
        if (uses && i % step == 0 && here + 16 <= size) {
            const uint32_t spot = u32(image + here + 12);
            uint8_t now[24];
            if (spot + sizeof(now) > size || !ps5_read(g->pid, at + spot, now, sizeof(now))) return false;
            looked++;
            written += memcmp(now, image + spot, sizeof(now)) != 0;
        }
        here += 12 + 4 * uses;
    }
    /* It does all of them in one go. A few may stay as they were. */
    return looked > 0 && written * 4 >= looked * 3;
}
