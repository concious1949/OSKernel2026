/*
 * C240 focused SIGILL delivery contract test (guest side).
 *
 * Two delivery classes are tested separately:
 *  - fault-generated (an illegal instruction / null deref traps in the CPU):
 *    the trap path must terminate (default) or deliver to a handler
 *    (custom). The unpatched kernel only queues the signal bit and returns
 *    to the same faulting PC, so the instruction retraps forever and the
 *    handler is never reached (the BuildStorm SIGILL storm).
 *  - kill-generated (kill(self, sig)): the signal bit is set from another
 *    execution path and delivered at the next syscall/yield boundary; this
 *    exercises the delivery machinery itself (no-retrap regression check).
 *
 * Sub-tests (each prints SIGTST test=<name> status=OK/FAIL detail=...):
 *   1. default-fault - illegal instruction, default disposition: must die
 *      with exit 132 (128+SIGILL).
 *   2. default-kill  - kill(self, SIGILL), default disposition: exit 132.
 *   3. custom-fault  - illegal instruction with a counting handler that
 *      recovers via siglongjmp: handler must run exactly once.
 *   4. custom-kill   - kill(self, SIGILL) with the same handler: exactly one
 *      run, recovery.
 *   5. ignored-kill  - SIG_IGN then kill(self, SIGILL): child must survive
 *      and exit 0 (signal ignored).
 *   6. blocked-fault - SIGILL blocked in the sigmask, then an illegal
 *      instruction. Delivery is skipped while the signal is masked, so an
 *      unpatched kernel retraps the faulting instruction forever (the storm)
 *      and the bounded parent wait FAILs; C240's direct default-action
 *      termination in the trap path exits 132 immediately.
 *   7. segv-default-kill - kill(self, SIGSEGV), default: exit 139.
 *   8. segv-custom-kill  - SIGSEGV handler + kill: exactly one run.
 *
 * Every child is bounded by the parent: if it does not exit within
 * CHILD_TIMEOUT_S the parent kills it and the sub-test FAILs.
 *
 * Exit status 0 iff every sub-test passes; final line:
 * SIGTST status=OK failures=0 | SIGTST status=FAIL failures=N.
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

#define CHILD_TIMEOUT_S 10

static int failures;

static void report(const char *name, int ok, const char *detail)
{
    if (!ok)
        failures++;
    printf("SIGTST test=%s status=%s detail=%s\n", name,
           ok ? "OK" : "FAIL", detail);
    fflush(stdout);
}

static void illegal_instruction(void)
{
#if defined(__loongarch__)
    /* 0xdeadbeef: reserved LoongArch opcode (0x37) -> IllegalInstruction. */
    __asm__ volatile(".word 0xdeadbeef" ::: "memory");
#elif defined(__riscv)
    /* 0xffffffff: reserved CUSTOM-0 opcode (0x7f) -> IllegalInstruction.
     * (0xdeadbeef is a valid JAL on RISC-V and must not be used.) */
    __asm__ volatile(".word 0xffffffff" ::: "memory");
#else
#error "unsupported architecture"
#endif
}

/* wait up to CHILD_TIMEOUT_S for `pid`; returns -2 on timeout, else the raw
 * wait status. Kills the child on timeout. */
static int wait_bounded(pid_t pid)
{
    time_t start = time(NULL);
    for (;;) {
        int status = 0;
        pid_t r = waitpid(pid, &status, WNOHANG);
        if (r == pid)
            return status;
        if (r < 0) {
            if (errno == EINTR)
                continue;
            return -3;
        }
        if (time(NULL) - start >= CHILD_TIMEOUT_S) {
            kill(pid, SIGKILL);
            waitpid(pid, NULL, 0);
            return -2;
        }
        usleep(50 * 1000);
    }
}

static sigjmp_buf jmp_env;
static volatile sig_atomic_t handler_runs;

static void sigill_handler(int sig)
{
    (void)sig;
    handler_runs++;
    siglongjmp(jmp_env, 1);
}

static void segv_handler(int sig)
{
    (void)sig;
    handler_runs++;
    siglongjmp(jmp_env, 1);
}

static void install_handler(int sig, void (*h)(int))
{
    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = h;
    sigemptyset(&sa.sa_mask);
    sigaction(sig, &sa, NULL);
}

/* status text helper */
static void status_text(int status, char *d, size_t n)
{
    if (status == -2)
        snprintf(d, n, "child retrapped forever; killed at bound");
    else if (status == -3)
        snprintf(d, n, "waitpid error");
    else if (WIFEXITED(status))
        snprintf(d, n, "exit %d", WEXITSTATUS(status));
    else if (WIFSIGNALED(status))
        snprintf(d, n, "killed by signal %d", WTERMSIG(status));
    else
        snprintf(d, n, "status 0x%x", status);
}

int main(void)
{
    printf("SIGTST begin pid=%d\n", getpid());
    fflush(stdout);

    /* 1. default-fault: illegal instruction, default -> 132 */
    {
        char d[96];
        pid_t pid = fork();
        if (pid == 0) {
            illegal_instruction();
            _exit(77);
        }
        int status = wait_bounded(pid);
        int ok = (status >= 0 && WIFEXITED(status) &&
                  WEXITSTATUS(status) == 132);
        status_text(status, d, sizeof(d));
        if (ok)
            snprintf(d, sizeof(d), "died with 132 (128+SIGILL)");
        report("default-fault", ok, d);
    }

    /* 2. default-kill: kill(self, SIGILL), default -> 132 */
    {
        char d[96];
        pid_t pid = fork();
        if (pid == 0) {
            kill(getpid(), SIGILL);
            _exit(77);
        }
        int status = wait_bounded(pid);
        int ok = (status >= 0 && WIFEXITED(status) &&
                  WEXITSTATUS(status) == 132);
        status_text(status, d, sizeof(d));
        if (ok)
            snprintf(d, sizeof(d), "died with 132 (128+SIGILL)");
        report("default-kill", ok, d);
    }

    /* 3. custom-fault: handler must run exactly once and recover */
    {
        char d[96];
        pid_t pid = fork();
        if (pid == 0) {
            install_handler(SIGILL, sigill_handler);
            handler_runs = 0;
            if (sigsetjmp(jmp_env, 1) == 0) {
                illegal_instruction();
                _exit(78); /* fell through: no recovery */
            }
            _exit(handler_runs == 1 ? 0 : 79);
        }
        int status = wait_bounded(pid);
        int ok = (status >= 0 && WIFEXITED(status) &&
                  WEXITSTATUS(status) == 0);
        status_text(status, d, sizeof(d));
        if (ok)
            snprintf(d, sizeof(d), "handler ran exactly once, recovered");
        report("custom-fault", ok, d);
    }

    /* 4. custom-kill: kill-generated SIGILL to the handler */
    {
        char d[96];
        pid_t pid = fork();
        if (pid == 0) {
            install_handler(SIGILL, sigill_handler);
            handler_runs = 0;
            if (sigsetjmp(jmp_env, 1) == 0) {
                kill(getpid(), SIGILL);
                _exit(78);
            }
            _exit(handler_runs == 1 ? 0 : 79);
        }
        int status = wait_bounded(pid);
        int ok = (status >= 0 && WIFEXITED(status) &&
                  WEXITSTATUS(status) == 0);
        status_text(status, d, sizeof(d));
        if (ok)
            snprintf(d, sizeof(d), "handler ran exactly once, recovered");
        report("custom-kill", ok, d);
    }

    /* 5. ignored-kill: SIG_IGN then kill(self, SIGILL): survive, exit 0 */
    {
        char d[96];
        pid_t pid = fork();
        if (pid == 0) {
            signal(SIGILL, SIG_IGN);
            kill(getpid(), SIGILL);
            _exit(0);
        }
        int status = wait_bounded(pid);
        int ok = (status >= 0 && WIFEXITED(status) &&
                  WEXITSTATUS(status) == 0);
        status_text(status, d, sizeof(d));
        if (ok)
            snprintf(d, sizeof(d), "signal ignored, child survived");
        report("ignored-kill", ok, d);
    }

    /* 6. blocked-fault: SIGILL blocked, then an illegal instruction */
    {
        char d[96];
        pid_t pid = fork();
        if (pid == 0) {
            sigset_t set;
            sigemptyset(&set);
            sigaddset(&set, SIGILL);
            sigprocmask(SIG_BLOCK, &set, NULL);
            illegal_instruction();
            _exit(80);
        }
        int status = wait_bounded(pid);
        int ok = (status >= 0 && WIFEXITED(status) &&
                  WEXITSTATUS(status) == 132);
        status_text(status, d, sizeof(d));
        if (ok)
            snprintf(d, sizeof(d), "died with 132 despite blocked mask");
        report("blocked-fault", ok, d);
    }

    /* 7. segv-default-kill: kill(self, SIGSEGV), default -> 139 */
    {
        char d[96];
        pid_t pid = fork();
        if (pid == 0) {
            kill(getpid(), SIGSEGV);
            _exit(77);
        }
        int status = wait_bounded(pid);
        int ok = (status >= 0 && WIFEXITED(status) &&
                  WEXITSTATUS(status) == 139);
        status_text(status, d, sizeof(d));
        if (ok)
            snprintf(d, sizeof(d), "died with 139 (128+SIGSEGV)");
        report("segv-default-kill", ok, d);
    }

    /* 7. segv-custom-kill: SIGSEGV handler + kill: exactly one run */
    {
        char d[96];
        pid_t pid = fork();
        if (pid == 0) {
            install_handler(SIGSEGV, segv_handler);
            handler_runs = 0;
            if (sigsetjmp(jmp_env, 1) == 0) {
                kill(getpid(), SIGSEGV);
                _exit(78);
            }
            _exit(handler_runs == 1 ? 0 : 79);
        }
        int status = wait_bounded(pid);
        int ok = (status >= 0 && WIFEXITED(status) &&
                  WEXITSTATUS(status) == 0);
        status_text(status, d, sizeof(d));
        if (ok)
            snprintf(d, sizeof(d), "handler ran exactly once, recovered");
        report("segv-custom-kill", ok, d);
    }

    if (failures == 0) {
        printf("SIGTST status=OK failures=0\n");
        fflush(stdout);
        return 0;
    }
    printf("SIGTST status=FAIL failures=%d\n", failures);
    fflush(stdout);
    return 1;
}
