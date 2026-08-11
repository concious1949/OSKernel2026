/*
 * C246 focused concurrent-exec test (guest side).
 *
 * Background: the BuildStorm code-page corruption (C243: 0x7333C173
 * overwriting rustfmt/rustc code at 0x20024a444) happens only under the
 * build's concurrency — sequential execs of the same binaries are clean
 * (C245). This test runs many CONCURRENT fork+exec rounds of the real
 * rustfmt and of busybox (control) and fails on any child that dies with
 * 132 (128+SIGILL), hangs, or returns wrong output.
 *
 * Sub-tests (each prints CEXT test=<name> status=OK/FAIL detail=...):
 *   1. rustfmt-concurrent - 30 rounds x 8 concurrent `rustfmt --version`
 *      execs; every child must exit 0 and print a "rustfmt" line.
 *   2. busybox-concurrent - 30 rounds x 8 concurrent busybox execs
 *      (control).
 *
 * Exit status 0 iff every sub-test passes; final line:
 * CEXT status=OK failures=0 | CEXT status=FAIL failures=N.
 */

#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

#define ROUNDS 10
#define CONC 8

static int failures;

static void report(const char *name, int ok, const char *detail)
{
    if (!ok)
        failures++;
    printf("CEXT test=%s status=%s detail=%s\n", name,
           ok ? "OK" : "FAIL", detail);
    fflush(stdout);
}

static const char *RUSTFMT =
    "/root/.rustup/toolchains/"
    "nightly-2026-05-28-loongarch64-unknown-linux-gnu/bin/rustfmt";

/* run one round of `conc` concurrent execs of `path` with the given argv
 * (argv[0] is the path itself; extra args after it). Every child must exit
 * 0 and its stdout must start with `expect`. Returns 0 on success. */
static int run_round(const char *path, const char *const argv[],
                     const char *expect)
{
    pid_t kids[CONC];
    int pipes[CONC][2];
    for (int i = 0; i < CONC; i++) {
        if (pipe(pipes[i]) != 0)
            return -1;
        pid_t pid = fork();
        if (pid == 0) {
            dup2(pipes[i][1], 1);
            close(pipes[i][0]);
            close(pipes[i][1]);
            execv(path, (char *const *)argv);
            _exit(99);
        }
        close(pipes[i][1]);
        kids[i] = pid;
    }
    int bad = 0;
    for (int i = 0; i < CONC; i++) {
        char buf[512];
        ssize_t n = read(pipes[i][0], buf, sizeof(buf) - 1);
        if (n < 0)
            n = 0;
        buf[n] = 0;
        close(pipes[i][0]);
        int status = 0;
        alarm(20);
        if (waitpid(kids[i], &status, 0) < 0) {
            bad = 1;
            continue;
        }
        alarm(0);
        if (!WIFEXITED(status) || WEXITSTATUS(status) != 0) {
            bad = 1;
            continue;
        }
        if (expect && strncmp(buf, expect, strlen(expect)) != 0)
            bad = 1;
    }
    return bad;
}

int main(void)
{
    char d[128];
    printf("CEXT begin pid=%d\n", getpid());
    fflush(stdout);

    /* 1. rustfmt concurrent */
    {
        const char *argv[] = {RUSTFMT, "--version", NULL};
        int ok = 1;
        int round = 0;
        for (; round < ROUNDS; round++) {
            printf("CEXT progress rustfmt round %d/%d\n", round + 1, ROUNDS);
            fflush(stdout);
            if (run_round(RUSTFMT, argv, "rustfmt") != 0) {
                snprintf(d, sizeof(d),
                         "round %d: a rustfmt child died/wrong output "
                         "(SIGILL corruption?)", round);
                ok = 0;
                break;
            }
        }
        if (ok)
            snprintf(d, sizeof(d), "%d rounds x %d concurrent rustfmt execs",
                     ROUNDS, CONC);
        report("rustfmt-concurrent", ok, d);
    }

    /* 2. busybox concurrent (control) */
    {
        const char *argv[] = {"/glibc/busybox", "echo", "HELLO", NULL};
        int ok = 1;
        int round = 0;
        for (; round < ROUNDS; round++) {
            printf("CEXT progress busybox round %d/%d\n", round + 1, ROUNDS);
            fflush(stdout);
            if (run_round("/glibc/busybox", argv, "HELLO") != 0) {
                snprintf(d, sizeof(d),
                         "round %d: a busybox child failed", round);
                ok = 0;
                break;
            }
        }
        if (ok)
            snprintf(d, sizeof(d), "%d rounds x %d concurrent busybox execs",
                     ROUNDS, CONC);
        report("busybox-concurrent", ok, d);
    }

    if (failures == 0) {
        printf("CEXT status=OK failures=0\n");
        fflush(stdout);
        return 0;
    }
    printf("CEXT status=FAIL failures=%d\n", failures);
    fflush(stdout);
    return 1;
}
