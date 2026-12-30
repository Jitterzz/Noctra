/* The part of Noctra that touches the console.
 *
 * Copyright (C) 2026 Jitterzz. Based on XS-BO3-Zombies-PS5, Copyright (C) 2026 XyraLScripts,
 * which builds on BO2-PS5-Mod-Menu by TheRealRetro and DeadOps by ItsJokerZz (MIT, see
 * licenses/DeadOps-MIT.txt). How to pause the game, get memory from it and write into it
 * is theirs, and was worked out on a real console.
 * SPDX-License-Identifier: GPL-3.0-or-later */
#include "ps5.h"

#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdarg.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#include <machine/reg.h>
#include <sys/ptrace.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <sys/sysctl.h>
#include <sys/types.h>
#include <sys/user.h>
#include <sys/wait.h>

#include <ps5/kernel.h>

#ifndef VERSION
#define VERSION "dev"
#endif

#define FOLDER       "/data/noctra"
#define LOG_FILE     FOLDER "/noctra.log"
#define NEWEST_FILE  FOLDER "/newest.pid"
#define LOG_MAX      (256 * 1024)

#define TO_READ      0x4800000000000006ull  /* the rights of the console's crash reporter */
#define TO_DEBUG     0x4800000000010003ull  /* the rights of its debugger */

typedef struct { uint32_t app_id; uint64_t unknown; char title_id[16]; char rest[0x40]; } app_info;
int sceKernelGetAppInfo(pid_t pid, app_info *info);
int sceKernelSendNotificationRequest(int device, const void *request, size_t size, int blocking);

static const char *const TITLES[] = {
    "CUSA02290",    /* America, and some of Asia */
    "CUSA02624",    /* Europe and Australia */
    "CUSA03005",
};

/* ------------------------------------------------------------------ rights */

/* Reading another program's memory takes the crash reporter's rights. The SDK's own function
 * puts them on and off around every single read. Here they stay on for as long as there is
 * something to read, and come off for everything else. */
static uint64_t g_authid;
static uint8_t g_caps[16];
static bool g_reading;

static bool reading(bool on)
{
    const pid_t self = getpid();
    if (on == g_reading) return true;
    if (on) {
        uint8_t all[16];
        memset(all, 0xff, sizeof(all));
        g_authid = kernel_get_ucred_authid(self);
        if (!g_authid || kernel_get_ucred_caps(self, g_caps) != 0) return false;
        if (kernel_set_ucred_authid(self, TO_READ) != 0 || kernel_set_ucred_caps(self, all) != 0) {
            kernel_set_ucred_authid(self, g_authid);
            return false;
        }
    } else {
        kernel_set_ucred_authid(self, g_authid);
        kernel_set_ucred_caps(self, g_caps);
    }
    g_reading = on;
    return true;
}

static long now_ms(void)
{
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec * 1000L + t.tv_nsec / 1000000L;
}

static long g_started;

void ps5_log(const char *format, ...)
{
    char line[512];
    va_list more;
    const int start = snprintf(line, sizeof(line), "[%5ld s] ", g_started ? (now_ms() - g_started) / 1000 : 0L);
    va_start(more, format);
    int n = vsnprintf(line + start, sizeof(line) - (size_t)start - 1, format, more);
    va_end(more);
    if (n < 0) return;
    n += start;
    if (n > (int)sizeof(line) - 2) n = (int)sizeof(line) - 2;
    line[n++] = '\n';

    const int fd = open(LOG_FILE, O_WRONLY | O_CREAT | O_APPEND, 0666);
    if (fd < 0) return;
    (void)!write(fd, line, (size_t)n);
    fsync(fd);          /* on the disk at once, so the last line is still there after a crash */
    close(fd);
}

void ps5_tell(const char *text)
{
    struct { char unused[45]; char message[3075]; } request;
    reading(false);
    memset(&request, 0, sizeof(request));
    snprintf(request.message, sizeof(request.message), "Noctra\n%s", text);
    sceKernelSendNotificationRequest(0, &request, sizeof(request), 0);
    ps5_log("told you: %s", text);
}

void ps5_wait(int milliseconds) { usleep((useconds_t)milliseconds * 1000u); }

/* Sending Noctra again starts it afresh: the newest one writes its number here, and an older one
 * that sees another number stops. */
bool ps5_replaced(void)
{
    char text[16] = { 0 };
    const int fd = open(NEWEST_FILE, O_RDONLY);
    if (fd < 0) return false;
    const ssize_t n = read(fd, text, sizeof(text) - 1);
    close(fd);
    return n > 0 && atoi(text) != getpid();
}

void ps5_start(void)
{
    struct stat info;
    char text[16];
    const pid_t self = getpid();
    const intptr_t root = kernel_get_root_vnode();
    if (root) {
        kernel_set_proc_rootdir(self, root);
        kernel_set_proc_jaildir(self, root);
    }
    kernel_set_ucred_uid(self, 0);
    kernel_set_ucred_ruid(self, 0);
    kernel_set_ucred_svuid(self, 0);
    kernel_set_ucred_rgid(self, 0);
    kernel_set_ucred_svgid(self, 0);
    syscall(SYS_thr_set_name, -1, "Noctra.elf");

    mkdir(FOLDER, 0777);
    if (stat(LOG_FILE, &info) == 0 && info.st_size > LOG_MAX) unlink(LOG_FILE);

    const int n = snprintf(text, sizeof(text), "%d\n", (int)self), fd = open(NEWEST_FILE, O_WRONLY | O_CREAT | O_TRUNC, 0666);
    if (fd >= 0) {
        (void)!write(fd, text, (size_t)n);
        close(fd);
    }

    g_started = now_ms();
    const uint32_t firmware = kernel_get_fw_version();
    ps5_log("=== Noctra " VERSION ", PS5 firmware %x.%02x", firmware >> 24, (firmware >> 16) & 0xff);
}

/* ------------------------------------------------------------------ finding the game */

static bool title_of(pid_t pid, char out[17])
{
    app_info info;
    memset(&info, 0, sizeof(info));
    if (sceKernelGetAppInfo(pid, &info) != 0) return false;
    memcpy(out, info.title_id, 16);
    out[16] = '\0';
    return true;
}

int ps5_find_game(char title[17])
{
    int ask[4] = { CTL_KERN, KERN_PROC, KERN_PROC_PROC, 0 }, found = 0, other = 0;
    char now[17];
    size_t size = 0;
    reading(false);
    if (sysctl(ask, 4, NULL, &size, NULL, 0) != 0) return 0;
    size += size / 4;
    uint8_t *list = malloc(size);
    if (!list) return 0;
    if (sysctl(ask, 4, list, &size, NULL, 0) != 0) size = 0;

    const size_t least = offsetof(struct kinfo_proc, ki_comm) + sizeof("eboot.bin");
    for (uint8_t *p = list; p + least <= list + size && !found;) {
        int length;
        pid_t pid;
        memcpy(&length, p + offsetof(struct kinfo_proc, ki_structsize), sizeof(length));
        memcpy(&pid, p + offsetof(struct kinfo_proc, ki_pid), sizeof(pid));
        if (length < (int)least || p + length > list + size) break;
        /* a game can have helpers of its own, the game itself is the one called eboot.bin */
        const bool main_one = strncmp((const char *)p + offsetof(struct kinfo_proc, ki_comm), "eboot.bin", 9) == 0;
        if (pid > 1 && title_of(pid, now))
            for (size_t i = 0; i < sizeof(TITLES) / sizeof(TITLES[0]); i++)
                if (strcmp(now, TITLES[i]) == 0 && (main_one || !other)) {
                    memcpy(title, now, sizeof(now));
                    if (main_one) found = pid; else other = pid;
                }
        p += length;
    }
    free(list);
    return found ? found : other;
}

bool ps5_still_runs(int pid, const char *title)
{
    char now[17];
    reading(false);
    return title_of(pid, now) && strcmp(now, title) == 0;
}

static uint32_t le32(const uint8_t *p) { return p[0] | (uint32_t)p[1] << 8 | (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24; }

/* One text out of a param.sfo, the file that says what a game is. */
static bool sfo_text(const uint8_t *data, size_t size, const char *key, char *out, size_t out_size)
{
    if (size < 20 || le32(data) != 0x46535000) return false;
    const uint64_t keys = le32(data + 8), values = le32(data + 12), count = le32(data + 16);
    for (uint64_t i = 0; i < count && 20 + (i + 1) * 16 <= size; i++) {
        const uint8_t *e = data + 20 + i * 16;
        const uint64_t k = keys + (e[0] | (uint64_t)e[1] << 8), v = values + le32(e + 12), length = le32(e + 4);
        if (k >= size || !memchr(data + k, 0, size - k) || strcmp((const char *)data + k, key) != 0) continue;
        if (v > size || length > size - v || length == 0 || out_size == 0) return false;
        const size_t n = length < out_size ? (size_t)length : out_size;
        memcpy(out, data + v, n);
        out[n - 1] = '\0';
        return true;
    }
    return false;
}

/* An update has a file of its own next to the game's, so the highest number counts. */
bool ps5_game_version(const char *title, char *out, size_t size)
{
    static const char *const places[] = { "/user/patch/%s/param.sfo", "/user/appmeta/%s/param.sfo", "/system_data/priv/appmeta/%s/param.sfo" };
    static uint8_t data[64 * 1024];
    bool found = false;
    reading(false);
    for (size_t i = 0; i < sizeof(places) / sizeof(places[0]); i++) {
        char path[128], version[16];
        snprintf(path, sizeof(path), places[i], title);
        const int fd = open(path, O_RDONLY);
        if (fd < 0) continue;
        const ssize_t n = read(fd, data, sizeof(data));
        close(fd);
        if (n <= 0 || !sfo_text(data, (size_t)n, "APP_VER", version, sizeof(version))) continue;
        ps5_log("%s says %s", path, version);
        if (!found || strcmp(version, out) > 0) snprintf(out, size, "%s", version);
        found = true;
    }
    return found;
}

/* ------------------------------------------------------------------ its memory */

int ps5_pieces(int pid, piece *out, int most, uint64_t *first_code)
{
    int ask[4] = { CTL_KERN, KERN_PROC, KERN_PROC_VMMAP, pid }, count = 0;
    size_t size = 0;
    *first_code = 0;
    reading(false);
    if (sysctl(ask, 4, NULL, &size, NULL, 0) != 0 || size == 0 || size > 64 * 1024 * 1024) return 0;
    size += size / 3;
    uint8_t *list = malloc(size);
    if (!list) return 0;
    if (sysctl(ask, 4, list, &size, NULL, 0) != 0) size = 0;

    const size_t least = offsetof(struct kinfo_vmentry, kve_protection) + sizeof(int);
    for (uint8_t *p = list; p + least <= list + size && count < most;) {
        struct kinfo_vmentry e;
        int length;
        memcpy(&length, p, sizeof(length));
        if (length < (int)least || p + length > list + size) break;
        memset(&e, 0, sizeof(e));
        memcpy(&e, p, (size_t)length < sizeof(e) ? (size_t)length : sizeof(e));
        if (e.kve_end <= e.kve_start || (count && e.kve_start < out[count - 1].end)) {
            count = -1;
            break;
        }
        if (!*first_code && (e.kve_protection & 4)) *first_code = e.kve_start;
        out[count++] = (piece){ e.kve_start, e.kve_end, e.kve_protection, e.kve_type };
        p += length;
    }
    free(list);
    return count;
}

/* The same system call the SDK's mdbg_copyout makes. */
bool ps5_read(int pid, uint64_t at, void *out, size_t size)
{
    struct { uint64_t type, command; } command = { 1, 0x12 };
    struct { int32_t pid; uint64_t from, to, size; } what = { pid, at, (uint64_t)(uintptr_t)out, size };
    struct { int32_t status; uint64_t size; } result;
    if (!reading(true)) return false;
    do {
        memset(&result, 0, sizeof(result));
        if (syscall(573, &command, &what, &result) == -1 || result.size > what.size) return false;
        what.from += result.size;
        what.to += result.size;
        what.size -= result.size;
    } while (result.status != 0 && what.size && result.size);
    return true;
}

/* ------------------------------------------------------------------ changing it */

/* Noctra writes as the game's debugger. The other way, mdbg's write, says it worked on newer
 * firmware and copies nothing. The permissions of the game's memory are never changed, because
 * doing that from outside has frozen consoles. */

#define GETPID_NAME  "HoLVWNanBBc"
#define CALL_GETPID  20
#define CALL_MUNMAP  73
#define CALL_MMAP    477
#define READ_WRITE   3
#define PRIVATE_ANONYMOUS 0x1002
#define BLOCK        0x4000ull
#define REACH        0x7FFF0000ull          /* the game keeps 32 bit distances between scripts */

static bool g_lost;                         /* the game's registers could not be put back */

static int debugger(int what, pid_t pid, void *address, int data) { return (int)syscall(SYS_ptrace, what, pid, address, data); }

/* 0: stopped, 1: not yet, -1: gone */
static int wait_stopped(pid_t pid, int milliseconds)
{
    for (int waited = 0; waited <= milliseconds; waited += 5) {
        int status = 0;
        const pid_t r = waitpid(pid, &status, WNOHANG);
        if (r == pid) return WIFSTOPPED(status) ? 0 : -1;
        if (r < 0 && errno != EINTR) return -1;
        usleep(5000);
    }
    return 1;
}

static bool copy(int way, pid_t pid, uint64_t at, void *buffer, size_t size)
{
    for (size_t done = 0; done < size;) {
        struct ptrace_io_desc io = { .piod_op = way, .piod_offs = (void *)(uintptr_t)(at + done), .piod_addr = (uint8_t *)buffer + done, .piod_len = size - done };
        if (debugger(PT_IO, pid, &io, 0) != 0 || io.piod_len == 0 || io.piod_len > size - done) return false;
        done += io.piod_len;
    }
    return true;
}

static bool holds(pid_t pid, uint64_t at, const void *what, size_t size)
{
    uint8_t *now = malloc(size);
    bool same = now != NULL;
    for (int fill = 0; same && fill < 2; fill++) {
        memset(now, fill ? 0x5A : 0xA5, size);
        same = copy(PIOD_READ_D, pid, at, now, size) && memcmp(now, what, size) == 0;
    }
    free(now);
    return same;
}

/* The game makes a system call itself: one of its threads runs the instruction inside its own
 * getpid, step by step until that returns, and then gets its registers back. */
static long game_call(pid_t pid, uint64_t getpid_at, long number, uint64_t a, uint64_t b, uint64_t c, uint64_t d, uint64_t e, uint64_t f)
{
    struct reg saved, r;
    long result = -1;
    if (g_lost || debugger(PT_GETREGS, pid, &saved, 0) != 0) return -1;
    r = saved;
    r.r_rip = (register_t)(getpid_at + 0xA);
    r.r_rax = number;
    r.r_rdi = (register_t)a;
    r.r_rsi = (register_t)b;
    r.r_rdx = (register_t)c;
    r.r_r10 = (register_t)d;
    r.r_r8 = (register_t)e;
    r.r_r9 = (register_t)f;
    if (debugger(PT_SETREGS, pid, &r, 0) == 0)
        for (int i = 0; i < 200; i++) {
            if (debugger(PT_STEP, pid, (void *)1, 0) != 0 || wait_stopped(pid, 1000) != 0 || debugger(PT_GETREGS, pid, &r, 0) != 0) break;
            if (r.r_rsp > saved.r_rsp) {
                result = (long)r.r_rax;
                break;
            }
        }
    if (debugger(PT_SETREGS, pid, &saved, 0) != 0) g_lost = true;
    return result;
}

static uint64_t apart(uint64_t a, uint64_t b) { return a > b ? a - b : b - a; }

static uint64_t get_memory(pid_t pid, uint64_t near, size_t size)
{
    static const int64_t away[] = { -0x10000000ll, 0x10000000ll, -0x40000000ll };
    uint64_t call = (uint64_t)kernel_dynlib_resolve(pid, 0x2001, GETPID_NAME);
    if (!call) call = (uint64_t)kernel_dynlib_resolve(pid, 0x1, GETPID_NAME);
    if (!call) {
        ps5_log("the game's system calls weren't found");
        return 0;
    }

    /* a thread that was inside a system call can spoil the first one */
    bool works = false;
    for (int i = 0; i < 5 && !works; i++) works = game_call(pid, call, CALL_GETPID, 0, 0, 0, 0, 0, 0) == pid;
    if (!works) {
        ps5_log("the game doesn't answer system calls");
        return 0;
    }

    for (size_t i = 0; i < sizeof(away) / sizeof(away[0]); i++) {
        const uint64_t at = (uint64_t)game_call(pid, call, CALL_MMAP, (near + (uint64_t)away[i]) & ~(BLOCK - 1), size, READ_WRITE, PRIVATE_ANONYMOUS, (uint64_t)-1, 0);
        ps5_log("memory from the game: 0x%llx, %zu bytes", (unsigned long long)at, size);
        if (at < 0x10000 || at >= 0x80000000000ull || at % BLOCK) continue;        /* an error number */
        if (apart(at, near) < REACH && apart(at + size, near) < REACH) return at;
        game_call(pid, call, CALL_MUNMAP, at, size, 0, 0, 0, 0);
    }
    return 0;
}

static bool let_go(pid_t pid)
{
    for (int i = 0; i < 50; i++) {
        if (debugger(PT_DETACH, pid, (void *)1, 0) == 0) return true;
        if (errno == ESRCH) return true;    /* there is nothing left to let go */
        usleep(10000);
    }
    return false;
}

/* With the game paused: these 8 bytes, and nothing when they aren't what they should be. */
static outcome point(pid_t pid, uint64_t pointer_at, uint64_t from, uint64_t to)
{
    if (!holds(pid, pointer_at, &from, 8)) {
        ps5_log("the list doesn't lead to 0x%llx any more", (unsigned long long)from);
        return SAME;
    }
    const bool wrote = copy(PIOD_WRITE_D, pid, pointer_at, &to, 8);
    if (holds(pid, pointer_at, &to, 8)) return CHANGED;
    ps5_log(wrote ? "the list didn't change as it should" : "the list can't be changed");
    if (holds(pid, pointer_at, &from, 8)) return SAME;
    return copy(PIOD_WRITE_D, pid, pointer_at, &from, 8) && holds(pid, pointer_at, &from, 8) ? SAME : UNSURE;
}

typedef struct { uint64_t pointer_at, from, to; const uint8_t *script; size_t size; uint64_t *block; } job;

/* The list is touched last, when everything else is in place. */
static outcome put_in(pid_t pid, const job *j)
{
    if (!holds(pid, j->pointer_at, &j->from, 8)) {
        ps5_log("the debugger can't read the list, or it changed");
        return SAME;
    }
    if (!*j->block) *j->block = get_memory(pid, j->from, (j->size + BLOCK - 1) & ~(BLOCK - 1));
    if (g_lost) return UNSURE;
    if (!*j->block) return SAME;
    if (!copy(PIOD_WRITE_D, pid, *j->block, (void *)(uintptr_t)j->script, j->size) || !holds(pid, *j->block, j->script, j->size)) {
        ps5_log("the script didn't arrive");
        return SAME;
    }
    return point(pid, j->pointer_at, j->from, *j->block);
}

/* Pauses the game, does the one thing and lets the game go on. */
static outcome paused(pid_t pid, const job *j)
{
    outcome result = SAME;
    const pid_t self = getpid();
    reading(false);
    const uint64_t authid = kernel_get_ucred_authid(self);
    g_lost = false;
    if (!authid || kernel_set_ucred_authid(self, TO_DEBUG) != 0) {
        ps5_log("no debugger rights");
        return SAME;
    }

    const long start = now_ms();
    if (debugger(PT_ATTACH, pid, NULL, 0) != 0) {
        const int error = errno;
        kernel_set_ucred_authid(self, authid);
        ps5_log("the game can't be paused, error %d", error);
        return SAME;
    }
    const int stopped = wait_stopped(pid, 2000);
    if (stopped == 0) result = j->script ? put_in(pid, j) : point(pid, j->pointer_at, j->from, j->to);
    const bool free_again = let_go(pid);
    kernel_set_ucred_authid(self, authid);
    if (stopped) ps5_log(stopped > 0 ? "the game didn't pause" : "the game is gone");
    ps5_log("%s after %ld ms", !free_again ? "the game could NOT be let go" : g_lost ? "the game's registers could NOT be put back" : "the game goes on", now_ms() - start);
    return free_again && !g_lost ? result : UNSURE;
}

outcome ps5_place(int pid, uint64_t pointer_at, uint64_t old, const uint8_t *script, size_t size, uint64_t *block)
{
    const job j = { pointer_at, old, 0, script, size, block };
    return paused(pid, &j);
}

outcome ps5_point(int pid, uint64_t pointer_at, uint64_t from, uint64_t to)
{
    const job j = { pointer_at, from, to, NULL, 0, NULL };
    return paused(pid, &j);
}
