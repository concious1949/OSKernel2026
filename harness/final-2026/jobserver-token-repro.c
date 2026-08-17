// jobserver-token-repro.c — cargo jobserver token/pipe focused contract.
//
// Simulates the cargo jobserver shape that stalls the BuildStorm build at
// the ax-posix-api boundary: a parent owns a pipe, seeds N tokens, forks M
// children that inherit the write end, blocks on 1-byte token reads while
// the children exit, reaps them, releases the tokens, closes its own writer
// copy, and then MUST observe EOF (read -> 0). A permanent EWOULDBLOCK after
// every writer copy is gone is the systematic-stall mechanism (deterministic
// RED). EOF comes from the kernel's writer-strong-count release on child
// exit and close — exactly the property the stall depends on.
//
// Scenarios:
//   1. children exit normally (write end released by process exit)
//   2. one child opens a file, then exits (write end released after a held
//      fd is cleaned on exit)
//   3. two reader tasks drain one token stream concurrently
//
// Build: loongarch64-linux-gnu-gcc -static -O2 -o jobserver-token-la
//        (riscv64-linux-gnu-gcc ... -o jobserver-token-rv)

#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

#define TOKENS 8
#define CHILDREN 8

static int fail_count = 0;
static const char *g_test = "?";

#define CHECK(cond, msg)                                                       \
    do {                                                                       \
        if (cond) {                                                            \
            printf("JOBTOK test=%s status=OK detail=%s\n", g_test, msg);       \
        } else {                                                               \
            printf("JOBTOK test=%s status=FAIL detail=%s errno=%d\n",          \
                   g_test, msg, errno);                                        \
            fail_count++;                                                      \
        }                                                                      \
    } while (0)

static void run_child(int mode) {
    if (mode == 2) {
        // Hold an extra fd (and thus the inherited write end) briefly, then
        // exit normally: the kernel must release the write end on exit.
        int fd = open("/proc/uptime", O_RDONLY);
        if (fd >= 0) {
            sleep(1);
            close(fd);
        }
    }
    _exit(0);
}

static void drain_to_eof(int rx, int expected_tokens) {
    // Drain until every writer copy is gone; the read after that must be
    // EOF (0). A read that keeps returning EAGAIN/EWOULDBLOCK is the stall.
    char b;
    int got = 0;
    for (int i = 0; i < expected_tokens; i++) {
        ssize_t n = read(rx, &b, 1);
        if (n == 1) {
            got++;
        } else {
            break;
        }
    }
    CHECK(got == expected_tokens, "all tokens drained");
    int eof_seen = 0;
    for (int i = 0; i < expected_tokens * 4; i++) {
        ssize_t n = read(rx, &b, 1);
        if (n == 0) {
            eof_seen = 1;
            break;
        }
        if (n < 0 && errno != EAGAIN && errno != EWOULDBLOCK) {
            break;
        }
    }
    CHECK(eof_seen, "EOF observed after all writers closed");
}

static int run_parent(int mode, int concurrent) {
    int pipefd[2];
    CHECK(pipe(pipefd) == 0, "pipe created");
    if (fail_count) {
        return 1;
    }
    int rx = pipefd[0], tx = pipefd[1];

    char tokens[TOKENS];
    memset(tokens, 1, sizeof(tokens));
    CHECK(write(tx, tokens, sizeof(tokens)) == (ssize_t)sizeof(tokens),
          "token pool written");
    if (fail_count) {
        return 1;
    }

    pid_t kids[CHILDREN];
    for (int i = 0; i < CHILDREN; i++) {
        pid_t p = fork();
        if (p < 0) {
            CHECK(0, "fork");
            return 1;
        }
        if (p == 0) {
            run_child(mode);
        }
        kids[i] = p;
    }

    // C15 branch-4 fix (2026-08-16): close the parent's own write end
    // BEFORE draining, per the documented intent ("closes its own writer
    // copy, and then MUST observe EOF").  Without it the EOF check can
    // never succeed (the parent's writer is still alive) and the test
    // hangs on ANY kernel, Linux included — the 2/2 RV hangs were a test
    // construction bug, not a kernel defect (stallprobe capture
    // fdpipe-jobserver-token-sp-rv-…091547Z proved the binary was
    // blocked in read(3) while still holding tx=4).
    close(tx);

    if (concurrent) {
        // Two readers drain the stream together; each must observe EOF once
        // the writers are gone.
        pid_t r2 = fork();
        if (r2 == 0) {
            drain_to_eof(rx, 4);
            printf("JOBTOK test=%s status=%s failures=%d\n", g_test,
                   fail_count ? "FAIL" : "OK", fail_count);
            _exit(fail_count ? 1 : 0);
        }
        drain_to_eof(rx, 4);
        int st;
        waitpid(r2, &st, 0);
        CHECK(WIFEXITED(st) && WEXITSTATUS(st) == 0, "reader2 EOF");
    } else {
        drain_to_eof(rx, TOKENS);
    }

    // Reap the children; every child exit must have released its write-end
    // copy before the EOF check above.
    for (int i = 0; i < CHILDREN; i++) {
        int st;
        CHECK(waitpid(kids[i], &st, 0) == kids[i], "waitpid child");
    }
    close(rx);
    close(tx);
    return fail_count ? 1 : 0;
}

int main(int argc, char **argv) {
    int mode = 0;
    if (argc > 1) {
        mode = atoi(argv[1]);
    }
    g_test = "eof-after-normal-exit";
    if (run_parent(mode, 0)) {
        goto done;
    }
    g_test = "eof-after-child-held-fd-exit";
    if (run_parent(2, 0)) {
        goto done;
    }
    g_test = "eof-concurrent-readers";
    if (run_parent(mode, 1)) {
        goto done;
    }
done:
    printf("JOBTOK status=%s failures=%d\n", fail_count ? "FAIL" : "OK",
           fail_count);
    return fail_count ? 1 : 0;
}
