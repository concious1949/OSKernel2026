/*
 * C247 focused concurrent specific-wait4 test (guest side).
 *
 * Background: C246's concurrent exec rounds stalled with the parent stuck
 * in wait4(specific child) while other children exited. C244 proved the
 * simple specific wait works; this test isolates the CONCURRENT shape:
 * many children exit at once, the parent waits for each specific pid.
 *
 * Sub-tests (each prints W4C test=<name> status=OK/FAIL detail=...):
 *   1. concurrent-exit  - 8 children, each `_exit(i)`, parent waits for
 *      each specific pid in order. All 8 must reap with their codes.
 *   2. concurrent-exec  - 8 children each exec busybox echo (with pipes),
 *      parent waits for each specific pid.
 *   3. repeat           - sub-tests 1-2 repeated 5 rounds.
 *
 * Every wait is bounded by SIGALRM + siglongjmp (10 s).
 *
 * Exit status 0 iff every sub-test passes; final line:
 * W4C status=OK failures=0 | W4C status=FAIL failures=N.
 */

#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <setjmp.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

#define NCHILD 8
#define ROUNDS 5

static int failures;

static void report(const char *name, int ok, const char *detail)
{
    if (!ok)
        failures++;
    printf("W4C test=%s status=%s detail=%s\n", name,
           ok ? "OK" : "FAIL", detail);
    fflush(stdout);
}

static sigjmp_buf bail_env;

static void bail_handler(int sig)
{
    (void)sig;
    siglongjmp(bail_env, 1);
}

/* blocking specific waitpid bounded by 10 s; returns the status or -2 */
static int wait_one(pid_t pid)
{
    int status = 0;
    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = bail_handler;
    sigemptyset(&sa.sa_mask);
    sigaction(SIGALRM, &sa, NULL);
    alarm(10);
    if (sigsetjmp(bail_env, 1) == 0) {
        pid_t r = waitpid(pid, &status, 0);
        alarm(0);
        if (r < 0)
            return -3;
        return status;
    }
    alarm(0);
    return -2;
}

int main(void)
{
    char d[128];
    printf("W4C begin pid=%d\n", getpid());
    fflush(stdout);

    for (int round = 0; round < ROUNDS; round++) {
        /* 1. concurrent-exit */
        {
            pid_t kids[NCHILD];
            int ok = 1;
            for (int i = 0; i < NCHILD; i++) {
                pid_t pid = fork();
                if (pid == 0)
                    _exit(i + 1);
                kids[i] = pid;
            }
            for (int i = 0; i < NCHILD && ok; i++) {
                int st = wait_one(kids[i]);
                if (st == -2) {
                    snprintf(d, sizeof(d),
                             "round %d: waitpid(%d) hung", round, kids[i]);
                    ok = 0;
                } else if (st < 0 || !WIFEXITED(st) ||
                           WEXITSTATUS(st) != i + 1) {
                    snprintf(d, sizeof(d),
                             "round %d: waitpid(%d) status 0x%x", round,
                             kids[i], st);
                    ok = 0;
                }
            }
            if (ok)
                snprintf(d, sizeof(d), "round %d: %d concurrent exits reaped",
                         round, NCHILD);
            report("concurrent-exit", ok, d);
        }

        /* 2. concurrent-exec (busybox, with pipes) */
        {
            pid_t kids[NCHILD];
            int pipes[NCHILD][2];
            int ok = 1;
            for (int i = 0; i < NCHILD; i++) {
                if (pipe(pipes[i]) != 0) {
                    ok = 0;
                    break;
                }
                pid_t pid = fork();
                if (pid == 0) {
                    dup2(pipes[i][1], 1);
                    close(pipes[i][0]);
                    close(pipes[i][1]);
                    execl("/glibc/busybox", "busybox", "echo", "HELLO",
                          (char *)NULL);
                    _exit(99);
                }
                close(pipes[i][1]);
                kids[i] = pid;
            }
            for (int i = 0; i < NCHILD && ok; i++) {
                char buf[64];
                ssize_t n = read(pipes[i][0], buf, sizeof(buf) - 1);
                if (n < 0)
                    n = 0;
                buf[n] = 0;
                close(pipes[i][0]);
                int st = wait_one(kids[i]);
                if (st == -2) {
                    snprintf(d, sizeof(d),
                             "round %d: waitpid(%d) hung", round, kids[i]);
                    ok = 0;
                } else if (st < 0 || !WIFEXITED(st) ||
                           WEXITSTATUS(st) != 0 ||
                           strncmp(buf, "HELLO", 5) != 0) {
                    snprintf(d, sizeof(d),
                             "round %d: waitpid(%d) status 0x%x out=%s",
                             round, kids[i], st, buf);
                    ok = 0;
                }
            }
            if (ok)
                snprintf(d, sizeof(d), "round %d: %d concurrent execs reaped",
                         round, NCHILD);
            report("concurrent-exec", ok, d);
        }
    }

    if (failures == 0) {
        printf("W4C status=OK failures=0\n");
        fflush(stdout);
        return 0;
    }
    printf("W4C status=FAIL failures=%d\n", failures);
    fflush(stdout);
    return 1;
}
