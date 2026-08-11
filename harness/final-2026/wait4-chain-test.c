/*
 * C244 focused blocking-wait4 chain test (guest side).
 *
 * Background: the BuildStorm stall (C243 diagnostic) is a wait chain —
 * tg-xtask main blocked in wait4(child), that child (busybox) blocked in
 * wait4(-1), bash blocked in wait4(-1), with tee blocked on the stdout
 * pipe and the workers on consistent cond waits. The futex machinery is
 * healthy. This test exercises the BLOCKING wait4 path (no WNOHANG polling)
 * because earlier focused tests polled with WNOHANG, which can mask a lost
 * child-exit wakeup.
 *
 * Sub-tests (each prints W4T test=<name> status=OK/FAIL detail=...):
 *   1. signal-death - parent blocks in waitpid(pid); child dies by default
 *      SIGILL (exit 132). Contract: waitpid returns pid, WEXITSTATUS 132.
 *   2. normal-exit  - parent blocks in waitpid(pid); child _exit(7).
 *      Contract: returns pid, WEXITSTATUS 7.
 *   3. wait-any     - two children; one exits 3, one sleeps 30 s; parent
 *      blocks in waitpid(-1). Contract: returns the exited child (3).
 *   4. nested-chain - grandparent forks parent; parent forks child; child
 *      exits 5; parent blocks in waitpid, grandparent blocks in waitpid.
 *      Contract: both complete with 5.
 *
 * Every blocking wait is bounded by SIGALRM + siglongjmp (20 s) so a
 * wakeup loss is reported as FAIL instead of hanging the guest.
 *
 * Exit status 0 iff every sub-test passes; final line:
 * W4T status=OK failures=0 | W4T status=FAIL failures=N.
 */

#define _GNU_SOURCE
#include <errno.h>
#include <setjmp.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

static int failures;

static void report(const char *name, int ok, const char *detail)
{
    if (!ok)
        failures++;
    printf("W4T test=%s status=%s detail=%s\n", name,
           ok ? "OK" : "FAIL", detail);
    fflush(stdout);
}

static sigjmp_buf bail_env;
static volatile sig_atomic_t bailed;

static void bail_handler(int sig)
{
    (void)sig;
    bailed = 1;
    siglongjmp(bail_env, 1);
}

/* Blocking waitpid bounded by 20 s; returns the raw wait status or -2 on
 * timeout. */
static int wait_blocking(pid_t pid)
{
    int status = 0;
    bailed = 0;
    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = bail_handler;
    sigemptyset(&sa.sa_mask);
    sigaction(SIGALRM, &sa, NULL);
    alarm(20);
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

static void illegal_instruction(void)
{
#if defined(__loongarch__)
    __asm__ volatile(".word 0xdeadbeef" ::: "memory");
#elif defined(__riscv)
    __asm__ volatile(".word 0xffffffff" ::: "memory");
#else
#error "unsupported architecture"
#endif
}

int main(void)
{
    char d[128];
    printf("W4T begin pid=%d\n", getpid());
    fflush(stdout);

    /* 1. signal-death: child dies by default SIGILL (132) */
    {
        pid_t pid = fork();
        if (pid == 0) {
            illegal_instruction();
            _exit(77);
        }
        int st = wait_blocking(pid);
        int ok = (st >= 0 && WIFEXITED(st) && WEXITSTATUS(st) == 132);
        if (st == -2)
            snprintf(d, sizeof(d),
                     "blocking waitpid never observed the SIGILL death");
        else if (WIFEXITED(st))
            snprintf(d, sizeof(d), "child exit %d", WEXITSTATUS(st));
        else
            snprintf(d, sizeof(d), "status 0x%x", st);
        report("signal-death", ok, d);
    }

    /* 2. normal-exit */
    {
        pid_t pid = fork();
        if (pid == 0)
            _exit(7);
        int st = wait_blocking(pid);
        int ok = (st >= 0 && WIFEXITED(st) && WEXITSTATUS(st) == 7);
        if (st == -2)
            snprintf(d, sizeof(d),
                     "blocking waitpid never observed the normal exit");
        else if (WIFEXITED(st))
            snprintf(d, sizeof(d), "child exit %d", WEXITSTATUS(st));
        else
            snprintf(d, sizeof(d), "status 0x%x", st);
        report("normal-exit", ok, d);
    }

    /* 3. wait-any: two children, one exits */
    {
        pid_t a = fork();
        if (a == 0)
            _exit(3);
        pid_t b = fork();
        if (b == 0) {
            sleep(30);
            _exit(9);
        }
        int st = wait_blocking(-1);
        int ok = (st >= 0 && WIFEXITED(st) && WEXITSTATUS(st) == 3);
        if (st == -2)
            snprintf(d, sizeof(d),
                     "blocking waitpid(-1) never returned");
        else if (WIFEXITED(st))
            snprintf(d, sizeof(d), "reaped exit %d", WEXITSTATUS(st));
        else
            snprintf(d, sizeof(d), "status 0x%x", st);
        report("wait-any", ok, d);
        kill(b, SIGKILL);
        wait_blocking(b);
    }

    /* 4. nested-chain: grandparent -> parent -> child */
    {
        pid_t gp = fork();
        if (gp == 0) {
            pid_t p = fork();
            if (p == 0) {
                _exit(5);
            }
            int st = wait_blocking(p);
            _exit(WIFEXITED(st) && WEXITSTATUS(st) == 5 ? 0 : 91);
        }
        int st = wait_blocking(gp);
        int ok = (st >= 0 && WIFEXITED(st) && WEXITSTATUS(st) == 0);
        if (st == -2)
            snprintf(d, sizeof(d),
                     "grandparent wait never observed the chain");
        else if (WIFEXITED(st))
            snprintf(d, sizeof(d), "grandparent saw exit %d",
                     WEXITSTATUS(st));
        else
            snprintf(d, sizeof(d), "status 0x%x", st);
        report("nested-chain", ok, d);
    }

    if (failures == 0) {
        printf("W4T status=OK failures=0\n");
        fflush(stdout);
        return 0;
    }
    printf("W4T status=FAIL failures=%d\n", failures);
    fflush(stdout);
    return 1;
}
