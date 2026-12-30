/* What Noctra knows about Black Ops III 1.33, and how it looks at the running game.
 * Nothing in here touches the console directly, that is ps5.h, so all of it can be tried
 * on a PC against a pretend game (see test/).
 *
 * Copyright (C) 2026 Jitterzz. Based on XS-BO3-Zombies-PS5, Copyright (C) 2026 XyraLScripts.
 * SPDX-License-Identifier: GPL-3.0-or-later */
#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#include "ps5.h"

/* The game's list of scripts has rows of three values: where the name is, the size, and where
 * the script is. This is the row of the script that Noctra stands in for, counted from where
 * the game is loaded. Two projects that run on 1.33 agree on it: PS4-BO3-GSC-Injector
 * (0x547EEF0, with the usual 0x400000 in front) and XS-BO3-Zombies-PS5. */
#define ROW_AT       0x507EEF0ull
#define ROW_SIZE     0x18

/* What is being played: 0 Zombies, 1 Multiplayer, 2 Campaign, in the lowest four bits.
 * From Loadstone by Tazhys, which picks its script folder with it on 1.33. */
#define MODE_AT      0xBC20268ull
#define MODE_ZOMBIES 0

#define SCRIPT_NAME  "scripts/shared/duplicaterender_mgr.gsc"
#define LOBBY_NAME   "scripts/core/core_frontend.gsc"      /* only loaded in the menus */
#define MATCH_NAME   "scripts/zm/_zm.gsc"                  /* only loaded in a Zombies match */
#define SCRIPT_MAGIC 0x1C000A0D43534780ull                 /* the highest byte is the script version */
#define OWN_MAX      0x1000                                /* the game's own version of it is about 460 bytes */

typedef struct { uint64_t name, size, script; } row;

typedef struct {
    int      pid;
    uint64_t base;               /* where the game is loaded */
    piece   *pieces;             /* its memory, in order */
    int      piece_count;
    const piece *home;           /* the piece that holds the game's scripts */
} game;

typedef enum { ELSEWHERE, IN_LOBBY, IN_MATCH } place;

/* What a walk through the list found. */
typedef struct {
    int      scripts, zombies, multiplayer, campaign;
    int      closed;             /* rows whose name is in memory that is left alone */
    bool     lobby, match;
    uint64_t match_at;           /* a row that is only there during a match, 0 for none */
    row      match_row;
} list_view;

/* Asks the console for the game's memory again. False while it isn't there or not in order. */
bool game_refresh(game *g);
/* Two looks three seconds apart: is the game just sitting there? While something loads, it
 * adds and removes hundreds of pieces of memory. */
bool game_is_calm(game *g);
/* 0 Zombies, 1 Multiplayer, 2 Campaign, other numbers for none of them, -1 when it can't be read. */
int  game_mode(const game *g);
/* Reads the row and finds the piece of memory that holds the scripts. NULL when all is well,
 * otherwise what is wrong. */
const char *game_find_script(game *g, row *r);
/* Walks the list of scripts. */
void game_list(game *g, list_view *v);
place game_where(const list_view *v);
/* Is this the game's own small script, and not somebody's menu? */
bool game_own_script(const game *g, uint64_t at, uint64_t size, uint32_t *checksum);
/* The game keeps every script right behind its name. This finds it there when the row
 * leads somewhere else, for example to a Noctra that was sent before. 0 when it isn't there. */
uint64_t game_script_behind_name(const game *g, const row *r);

/* NULL when a range is ordinary memory that may be read, otherwise why not. */
const char *game_not_safe(const game *g, uint64_t at, size_t size);

/* Has the game linked our script? It then writes into it, at every place that calls a function. */
bool game_has_linked(const game *g, uint64_t at, const uint8_t *image, size_t size);
