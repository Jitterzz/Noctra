/* Everything that touches the console. ps5.c does it for real, test/pretend.c pretends.
 *
 * Copyright (C) 2026 Jitterzz. Based on XS-BO3-Zombies-PS5, Copyright (C) 2026 XyraLScripts.
 * SPDX-License-Identifier: GPL-3.0-or-later */
#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

/* A piece of a program's memory, the way the system lists it. */
typedef struct { uint64_t start, end; int access, kind; } piece;

/* CHANGED: the game's list leads to the new place. SAME: it still leads to the old one.
 * UNSURE: neither is certain, or the game couldn't be let go. */
typedef enum { CHANGED, SAME, UNSURE } outcome;

void ps5_start(void);                                   /* rights for this program, its folder, its log */
void ps5_log(const char *format, ...) __attribute__((format(printf, 1, 2)));
void ps5_tell(const char *text);                        /* a message in the corner of the TV */
void ps5_wait(int milliseconds);
bool ps5_replaced(void);                                /* has a newer Noctra been sent since? */

int  ps5_find_game(char title[17]);                     /* Black Ops III's process, 0 when it isn't running */
bool ps5_still_runs(int pid, const char *title);
bool ps5_game_version(const char *title, char *out, size_t size);   /* "01.33" */

/* The memory of a program, in order. 0 when the console doesn't give it, -1 when it isn't in order. */
int  ps5_pieces(int pid, piece *out, int most, uint64_t *first_code);
bool ps5_read(int pid, uint64_t at, void *out, size_t size);

/* Pauses the game, puts a script into memory of its own and makes the pointer at `pointer_at`
 * lead there instead of to `old`. With *block 0 it first gets that memory from the game, within
 * 2 GB of `old`, and says in *block where it is. */
outcome ps5_place(int pid, uint64_t pointer_at, uint64_t old, const uint8_t *script, size_t size, uint64_t *block);
/* Pauses the game and makes the pointer lead from `from` to `to`. Only these 8 bytes are written,
 * and only when it still leads to `from`. */
outcome ps5_point(int pid, uint64_t pointer_at, uint64_t from, uint64_t to);
