/* Noctra's loader. Sent once, it stays in the background and looks after Black Ops III:
 *
 *   1. It waits until the game is in the Zombies lobby and sitting still.
 *   2. It pauses the game for a moment, puts the menu into memory of its own, and makes the
 *      game's list of scripts lead to it in place of one small script that does nothing.
 *   3. When a match has loaded the menu, it makes the list lead to the game's own script again.
 *      The menu that is running keeps running. The lobby, Multiplayer and Campaign can't load a
 *      Zombies script, so they must never find it there.
 *   4. Back in the lobby, it starts over for the next match.
 *
 * No file of the game is changed, and closing the game undoes everything.
 *
 * Copyright (C) 2026 Jitterzz. The way in is from XS-BO3-Zombies-PS5, Copyright (C) 2026 XyraLScripts.
 * SPDX-License-Identifier: GPL-3.0-or-later */
#include "game.h"
#include "ps5.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define GAME_VERSION "01.33"

#define SETTLE   20             /* seconds a match gets after it loaded the menu */
#define PATIENCE 90             /* after this many, it isn't going to get any calmer */
#define NO_MENU  60             /* seconds in a match without the menu, then it isn't coming */

extern const uint8_t menu_script[], menu_script_end[];

typedef struct {
    game     g;
    char     title[17];
    uint64_t pointer_at;        /* where the list says where the script is */
    uint64_t own;               /* the game's own script */
    uint64_t block[2];          /* ours, taking turns, so the last match's is never written over */
    int      turn;
    uint8_t *image;
    size_t   size;
    bool     in;                /* does the list lead to ours? */
    uint64_t match_at;          /* a row of the list that is there for as long as the match is */
    row      match_row;
    int      mode, spot;        /* what the log was last told */
} session;

/* ------------------------------------------------------------------ small helpers */

static bool going_on(const session *s) { return !ps5_replaced() && ps5_still_runs(s->g.pid, s->title); }

static int look_mode(session *s)
{
    static const char *const names[] = { "Zombies", "Multiplayer", "Campaign" };
    const int mode = game_mode(&s->g);
    if (mode != s->mode) ps5_log("mode %d, %s", mode, mode >= 0 && mode < 3 ? names[mode] : "none yet");
    return s->mode = mode;
}

static place look_place(session *s)
{
    static const char *const names[] = { "somewhere else", "in the lobby", "in a Zombies match" };
    list_view v;
    game_list(&s->g, &v);
    const place where = game_where(&v);
    if ((int)where != s->spot)
        ps5_log("the game is %s: %d scripts (%d Zombies, %d Multiplayer, %d Campaign), %d closed, %d pieces of memory", names[where], v.scripts, v.zombies, v.multiplayer, v.campaign, v.closed, s->g.piece_count);
    s->spot = where;
    s->match_at = where == IN_MATCH ? v.match_at : 0;
    s->match_row = v.match_row;
    return where;
}

/* One small read tells if the match is still on. Asking for all of the game's memory takes long
 * enough to notice while you play. */
static bool match_goes_on(const session *s)
{
    row now;
    return s->match_at && ps5_read(s->g.pid, s->match_at, &now, sizeof(now)) && memcmp(&now, &s->match_row, sizeof(now)) == 0;
}

/* ------------------------------------------------------------------ in and out */

/* Makes the list lead to the game's own script again. This has to work, so it tries for a while. */
static bool take_out(session *s, const char *why)
{
    if (!s->in) return true;
    ps5_log("taking the menu out: %s", why);
    for (int tries = 0; tries < 8 && going_on(s); tries++) {
        const outcome o = ps5_point(s->g.pid, s->pointer_at, s->block[s->turn], s->own);
        if (o == CHANGED) {
            s->in = false;
            s->turn = !s->turn;
            return true;
        }
        if (o == UNSURE) break;
        ps5_wait(1500);
    }
    if (going_on(s)) ps5_tell("Something went wrong. Please close Black Ops III now.");
    return false;
}

/* Finds the game's own script. A Noctra that was sent before may have left its menu in the list,
 * so then this puts the game's own back first. NULL when all is well. */
static const char *find_own(session *s)
{
    row r;
    uint32_t checksum;
    const char *wrong = game_find_script(&s->g, &r);
    if (wrong) return wrong;

    s->pointer_at = s->g.base + ROW_AT + offsetof(row, script);
    s->own = r.script;
    if (!game_own_script(&s->g, r.script, r.size, &checksum)) {
        s->own = game_script_behind_name(&s->g, &r);
        if (!s->own) return "the script isn't the one Noctra knows";
        ps5_log("the list leads to a menu that was sent before");
        if (ps5_point(s->g.pid, s->pointer_at, r.script, s->own) != CHANGED) return "the older menu can't be taken out";
        if (!game_own_script(&s->g, s->own, r.size, &checksum)) return "the script isn't the one Noctra knows";
    }
    memcpy(s->image + 8, &checksum, 4);         /* the game compares this one */
    return NULL;
}

/* Returns false when it can't be done now, and says so when it never can. */
static bool put_in(session *s)
{
    const char *wrong = find_own(s);
    if (wrong) {
        ps5_log("not now: %s", wrong);
        return false;
    }

    const outcome o = ps5_place(s->g.pid, s->pointer_at, s->own, s->image, s->size, &s->block[s->turn]);
    if (o == UNSURE) {
        ps5_tell("Something went wrong. Please close Black Ops III now.");
        return false;
    }
    if (o != CHANGED) return false;
    s->in = true;
    ps5_log("the menu is in, at 0x%llx", (unsigned long long)s->block[s->turn]);
    return true;
}

/* ------------------------------------------------------------------ one lobby, one match */

/* Waits for the Zombies lobby. False when the game was closed or a newer Noctra was sent. */
static bool wait_for_lobby(session *s)
{
    for (;; ps5_wait(3000)) {
        if (!going_on(s)) return false;
        if (match_goes_on(s) || !game_refresh(&s->g)) continue;
        if (look_mode(s) != MODE_ZOMBIES) continue;

        row r;                                  /* tells which memory holds the scripts */
        if (game_find_script(&s->g, &r)) continue;
        if (look_place(s) != IN_LOBBY || !game_is_calm(&s->g)) continue;

        /* the three seconds are over, is it all still true? */
        if (look_mode(s) == MODE_ZOMBIES && !game_find_script(&s->g, &r) && look_place(s) == IN_LOBBY) return true;
    }
}

typedef enum { GONE, LEFT, NOT_LOADED, LOADED } ending;

/* The menu is in. Waits until a match has loaded it. */
static ending wait_for_match(session *s)
{
    int without = 0;
    for (int n = 1;; n++) {
        ps5_wait(2000);
        if (!going_on(s)) return GONE;
        if (game_has_linked(&s->g, s->block[s->turn], s->image, s->size)) return LOADED;

        const int mode = look_mode(s);
        if (mode == 1 || mode == 2) return LEFT;

        /* a look at the whole list takes longer, so not every time */
        row r;
        if (n % 5 == 0 && game_refresh(&s->g) && !game_find_script(&s->g, &r)) {
            without = look_place(s) == IN_MATCH ? without + 10 : 0;
            if (without >= NO_MENU) return NOT_LOADED;
        }
    }
}

/* A match has the menu. Gives it a moment, then takes the menu out of the list. */
static bool settle(session *s)
{
    ps5_log("a match has loaded the menu");
    for (int waited = 0; waited < SETTLE; waited += 2) {
        ps5_wait(2000);
        if (!going_on(s)) return false;
    }
    for (int waited = SETTLE; waited < PATIENCE && !game_is_calm(&s->g); waited += 5) {
        ps5_wait(2000);
        if (!going_on(s)) return false;
    }
    look_place(s);                              /* finds the row that says the match is on */
    return take_out(s, "the match has it");
}

/* ------------------------------------------------------------------ the whole evening */

/* From the moment the game runs until it is closed. */
static void look_after(session *s)
{
    char version[16] = "?";
    const bool known = ps5_game_version(s->title, version, sizeof(version));
    ps5_log("Black Ops III is running: %s, version %s, process %d", s->title, version, s->g.pid);
    if (known && strcmp(version, GAME_VERSION) != 0) {
        char text[160];
        snprintf(text, sizeof(text), "Noctra is made for version 1.33 of Black Ops III and yours is %s, so nothing was changed.", version);
        ps5_tell(text);
        while (going_on(s)) ps5_wait(5000);
        return;
    }

    int failed = 0;
    while (wait_for_lobby(s)) {
        if (!put_in(s)) {
            if (++failed == 5) ps5_tell("I can't get the menu into the game. Close Black Ops III, open it and go back to Zombies.");
            ps5_wait(failed < 5 ? 5000 : 30000);
            continue;
        }
        failed = 0;
        ps5_tell("The menu is in. Start your Zombies match.");

        const ending how = wait_for_match(s);
        if (how == GONE) return;
        if (how == LEFT) {
            take_out(s, "you left Zombies");
            continue;
        }
        if (how == NOT_LOADED) {
            take_out(s, "the match started without it");
            ps5_tell("This match started without the menu. Go back to the lobby and start it again.");
            continue;
        }
        if (settle(s)) ps5_tell("Ready. Hold L2 and press R3.\nYou can leave this match whenever you want.");
        else if (!going_on(s)) return;
    }
}

int main(void)
{
    static session s;
    ps5_start();

    s.size = (size_t)(menu_script_end - menu_script);
    s.image = malloc(s.size);
    if (!s.image) return 1;

    bool told = false;
    while (!ps5_replaced()) {
        uint8_t *image = s.image;
        const size_t size = s.size;
        memset(&s, 0, sizeof(s));
        s.image = image;
        s.size = size;
        s.mode = s.spot = -2;
        memcpy(s.image, menu_script, s.size);

        s.g.pid = ps5_find_game(s.title);
        if (!s.g.pid) {
            if (!told) ps5_tell("Open Black Ops III and go to Zombies. I'll do the rest.");
            told = true;
            ps5_wait(3000);
            continue;
        }
        if (!told) ps5_tell("Go to the Zombies lobby. I'll do the rest.");
        told = true;
        look_after(&s);
        ps5_log("Black Ops III was closed");
    }
    ps5_log("=== a newer Noctra took over");
    return 0;
}
