// statx-contract-repro.c — statx semantics contract.
//
// The stalled rustc repeatedly statx()es core build artifacts
// (deps/core-*.d, libcore-*.rlib, libcore-*.rmeta, deps dir). If statx
// returns an error for a file that exists (or for a freshly written file),
// cargo/rustc believes the build graph is incomplete and waits forever.
// This contract verifies: existing file -> 0; missing -> ENOENT; freshly
// written file -> 0 immediately; repeated statx stable.

#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

static int fail_count = 0;
#define CHECK(cond, msg)                                                       \
    do {                                                                       \
        if (cond) {                                                            \
            printf("STATX test=%s status=OK detail=%s\n", g_test, msg);        \
        } else {                                                               \
            printf("STATX test=%s status=FAIL detail=%s errno=%d\n",           \
                   g_test, msg, errno);                                        \
            fail_count++;                                                      \
        }                                                                      \
    } while (0)

static const char *g_test = "?";

static int do_statx(const char *path) {
    struct statx st;
    memset(&st, 0, sizeof(st));
    return statx(AT_FDCWD, path, 0, STATX_BASIC_STATS, &st);
}

int main(void) {
    g_test = "existing-file";
    errno = 0;
    CHECK(do_statx("/glibc/busybox") == 0, "statx existing file ok");

    g_test = "missing-file";
    errno = 0;
    CHECK(do_statx("/glibc/definitely-not-here") == -1 && errno == ENOENT,
          "statx missing file ENOENT");

    g_test = "fresh-write-then-statx";
    int fd = open("/tmp/statx-probe.tmp", O_CREAT | O_WRONLY | O_TRUNC, 0644);
    CHECK(fd >= 0, "create tmp");
    if (fd >= 0) {
        CHECK(write(fd, "x", 1) == 1, "write tmp");
        close(fd);
        errno = 0;
        CHECK(do_statx("/tmp/statx-probe.tmp") == 0,
              "statx freshly written file ok");
        struct statx st;
        memset(&st, 0, sizeof(st));
        statx(AT_FDCWD, "/tmp/statx-probe.tmp", 0, STATX_BASIC_STATS, &st);
        CHECK(st.stx_size == 1, "fresh file size correct");
        unlink("/tmp/statx-probe.tmp");
    }

    g_test = "repeated-statx-stable";
    int stable = 1;
    for (int i = 0; i < 500; i++) {
        errno = 0;
        if (do_statx("/glibc/busybox") != 0) {
            stable = 0;
            break;
        }
        if ((i & 0x3f) == 0) {
            sched_yield();
        }
    }
    CHECK(stable, "500x statx existing file stable");

    g_test = "statx-dir";
    errno = 0;
    CHECK(do_statx("/glibc") == 0, "statx directory ok");

    printf("STATX status=%s failures=%d\n", fail_count ? "FAIL" : "OK",
           fail_count);
    return fail_count ? 1 : 0;
}
