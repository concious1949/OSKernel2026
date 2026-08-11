/*
 * C7 focused SA_SIGINFO / rt_sigframe ABI contract test (guest side).
 *
 * The kernel must deliver a real Linux/musl-compatible siginfo_t (a1) and
 * ucontext_t (a2) to three-argument SA_SIGINFO handlers, restore the full
 * machine context on sigreturn, and apply Linux handler-mask semantics
 * (old mask | sa_mask | {current signal} unless SA_NODEFER).
 *
 * The current kernel passes a1 = NULL to every handler (user/signal.rs) and
 * replaces the handler mask with sa_mask, so the first two sub-tests must be
 * RED and the third must be RED (nested re-delivery). Every handler NULL-
 * guards all accesses so a red is a clean marker, never a hang or recursion.
 *
 * Sub-tests (each prints SINFO test=<name> status=OK/FAIL detail=...):
 *   1. fault-siginfo - SA_SIGINFO SIGSEGV handler; deliberate store to
 *      FAULT_ADDR (0x40000000, unmapped on both arches). Handler must see
 *      si != NULL, si_signo == SIGSEGV, si_code == SEGV_MAPERR(1),
 *      si_addr == FAULT_ADDR, uc != NULL; then escapes via siglongjmp
 *      (returning from the handler would re-execute the faulting store).
 *   2. kill-canary   - SA_SIGINFO SIGUSR1 handler triggered by a raw kill
 *      syscall inside one inline-asm block that plants a canary in a
 *      callee-saved register and captures SP. Handler must see
 *      si_signo == SIGUSR1, si_code == SI_USER(0), si_pid/si_uid ==
 *      self, uc != NULL with pc/sp/canary-register matching the asm
 *      capture; returns normally (exercises sigreturn + resume).
 *   3. mask-reraise  - plain sa_handler SIGUSR1 (empty sa_mask) that
 *      re-raises the same signal once. Correct kernel auto-blocks the
 *      current signal: sequential deliveries, count == 2, max depth == 1.
 *      Broken kernel (mask := sa_mask) delivers nested: max depth == 2.
 *      A depth-16 guard turns any pathological recursion into a clean FAIL.
 *
 * The test defines its OWN kernel-ABI structs (ks_siginfo_t, ks_ucontext_t)
 * with compile-time offset checks instead of trusting the toolchain's
 * glibc headers: the kernel's UContext is a musl-layout clone and glibc's
 * riscv64/loongarch64 ucontext_t layouts differ from it. Pinning the kernel
 * ABI in-test turns any layout drift into a compile error, not a misread.
 *
 * Exit status 0 iff every sub-test passes; final line:
 * SINFO status=OK failures=0 | SINFO status=FAIL failures=N.
 */

#define _GNU_SOURCE
#include <errno.h>
#include <setjmp.h>
#include <signal.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#define CHILD_TIMEOUT_S 10
#define FAULT_ADDR 0x40000000UL
#define CANARY 0x5a5ac0deUL

/* ---- kernel-ABI siginfo_t (musl 64-bit layout, 128 bytes) ----
 * Field names avoid glibc's si_addr/si_pid/si_uid member macros (GNU
 * mode), which would expand inside our own definition. */
typedef struct {
    int si_signo;                 /* +0  */
    int si_errno;                 /* +4  */
    int si_code;                  /* +8  */
    int _pad;                     /* +12 */
    union {
        void *fault_addr;         /* +16: fault signals (si_addr) */
        struct {
            int sender_pid;       /* +16: SI_USER sender pid  */
            int sender_uid;       /* +20: SI_USER sender uid  */
        } sender;
    } _info;
    unsigned char _rest[104];     /* +24 .. +128 */
} ks_siginfo_t;
#define SI_ADDR(k) ((k)->_info.fault_addr)
#define SI_PID(k) ((k)->_info.sender.sender_pid)
#define SI_UID(k) ((k)->_info.sender.sender_uid)

_Static_assert(sizeof(ks_siginfo_t) == 128, "siginfo_t must be 128 bytes");
_Static_assert(offsetof(ks_siginfo_t, si_signo) == 0, "si_signo offset");
_Static_assert(offsetof(ks_siginfo_t, si_code) == 8, "si_code offset");
_Static_assert(offsetof(ks_siginfo_t, _info) == 16, "si_addr/si_pid offset");

/* ---- kernel-ABI ucontext_t (musl clone; only the fields we read) ---- */
#if defined(__riscv)
/* UContext: flags(8) link(8) stack(24) sigmask(128) MContext{gregs[32],...}
 * Kernel convention (musl riscv64): gregs[0] holds the faulting pc. */
typedef struct {
    unsigned long uc_flags;
    unsigned long uc_link;
    struct {
        void *ss_sp;
        int ss_flags;
        unsigned long ss_size;
    } uc_stack;
    unsigned long uc_sigmask[16];
    unsigned long uc_mc_gregs[32];
} ks_ucontext_t;
#define UC_PC(u) ((u)->uc_mc_gregs[0])
#define UC_SP(u) ((u)->uc_mc_gregs[2])  /* x2 */
#define UC_S1(u) ((u)->uc_mc_gregs[9])  /* x9 (s1) canary register */
_Static_assert(offsetof(ks_ucontext_t, uc_mc_gregs) == 168, "rv gregs offset");
_Static_assert(offsetof(ks_ucontext_t, uc_mc_gregs[2]) == 184, "rv sp offset");
_Static_assert(offsetof(ks_ucontext_t, uc_mc_gregs[9]) == 240, "rv s1 offset");
#elif defined(__loongarch__)
/* UContext: flags(8) link(8) stack(24) sigmask(128) _pad(8)
 * MContext: pc(8) gregs[32] ... */
typedef struct {
    unsigned long uc_flags;
    unsigned long uc_link;
    struct {
        void *ss_sp;
        int ss_flags;
        unsigned long ss_size;
    } uc_stack;
    unsigned long uc_sigmask[16];
    unsigned long _pad;
    unsigned long uc_mc_pc;
    unsigned long uc_mc_gregs[32];
} ks_ucontext_t;
#define UC_PC(u) ((u)->uc_mc_pc)
#define UC_SP(u) ((u)->uc_mc_gregs[3])   /* r3 */
#define UC_S1(u) ((u)->uc_mc_gregs[23])  /* r23 (s0) canary register */
_Static_assert(offsetof(ks_ucontext_t, uc_mc_pc) == 176, "la pc offset");
_Static_assert(offsetof(ks_ucontext_t, uc_mc_gregs) == 184, "la gregs offset");
_Static_assert(offsetof(ks_ucontext_t, uc_mc_gregs[3]) == 208, "la sp offset");
_Static_assert(offsetof(ks_ucontext_t, uc_mc_gregs[23]) == 368, "la s0 offset");
#else
#error "unsupported architecture"
#endif

static int failures;

static void report(const char *name, int ok, const char *detail)
{
    if (!ok)
        failures++;
    printf("SINFO test=%s status=%s detail=%s\n", name,
           ok ? "OK" : "FAIL", detail);
    fflush(stdout);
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

static void status_text(int status, char *d, size_t n)
{
    if (status == -2)
        snprintf(d, n, "child hung; killed at bound");
    else if (status == -3)
        snprintf(d, n, "waitpid error");
    else if (WIFEXITED(status))
        snprintf(d, n, "exit %d", WEXITSTATUS(status));
    else if (WIFSIGNALED(status))
        snprintf(d, n, "killed by signal %d", WTERMSIG(status));
    else
        snprintf(d, n, "status 0x%x", status);
}

/* ---- sub-test 1: fault-siginfo ---- */

static sigjmp_buf fault_env;
static volatile sig_atomic_t fault_handled;
static volatile sig_atomic_t fault_ok;
static volatile sig_atomic_t fault_code;

static void fault_handler(int sig, void *si, void *uc)
{
    (void)sig;
    fault_handled = 1;
    ks_siginfo_t *k = (ks_siginfo_t *)si;
    ks_ucontext_t *u = (ks_ucontext_t *)uc;
    if (k == NULL || u == NULL) {
        fault_code = 1; /* a1/a2 NULL: current-kernel red */
        siglongjmp(fault_env, 1);
        return;
    }
    if (k->si_signo != SIGSEGV)
        fault_code = 2;
    else if (k->si_code != 1) /* SEGV_MAPERR: no VMA at FAULT_ADDR */
        fault_code = 3;
    else if ((uintptr_t)SI_ADDR(k) != FAULT_ADDR)
        fault_code = 4;
    else
        fault_ok = 1;
    siglongjmp(fault_env, 1);
}

static void install_siginfo_handler(int sig, void (*h)(int, void *, void *))
{
    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_sigaction = (void (*)(int, siginfo_t *, void *))h;
    sa.sa_flags = SA_SIGINFO;
    sigemptyset(&sa.sa_mask);
    sigaction(sig, &sa, NULL);
}

/* ---- sub-test 2: kill-canary ---- */

static volatile sig_atomic_t canary_handled;
static volatile sig_atomic_t canary_si_ok;
static volatile sig_atomic_t canary_uc_ok;
static volatile sig_atomic_t canary_pc_ok;
static volatile sig_atomic_t canary_sp_ok;
static volatile sig_atomic_t canary_reg_ok;
static uintptr_t canary_sp_expected;
static uintptr_t canary_pc_seen;
static uintptr_t canary_sp_seen;
static int my_pid;
static int my_uid;

static void usr1_handler(int sig, void *si, void *uc)
{
    (void)sig;
    canary_handled = 1;
    ks_siginfo_t *k = (ks_siginfo_t *)si;
    ks_ucontext_t *u = (ks_ucontext_t *)uc;
    canary_si_ok = (k != NULL) && (k->si_signo == SIGUSR1) &&
                   (k->si_code == 0) && /* SI_USER */
                   (SI_PID(k) == my_pid) &&
                   (SI_UID(k) == my_uid);
    canary_uc_ok = (u != NULL);
    if (u != NULL) {
        canary_pc_seen = UC_PC(u);
        canary_sp_seen = UC_SP(u);
        /* The saved pc is the interrupted instruction (the kill ecall): a
         * sane code address. Alignment is 2 (RISC-V compressed streams can
         * put the ecall at a 2-aligned address); no upper bound — LA user
         * binaries live above 0x40000000. */
        canary_pc_ok = (canary_pc_seen > 0x1000) &&
                       ((canary_pc_seen & 1) == 0);
        canary_sp_ok = (canary_sp_seen == canary_sp_expected);
        canary_reg_ok = (UC_S1(u) == CANARY);
    }
}

/* One inline-asm block so the trap frame is captured mid-asm: s1/r23 holds
 * the canary and SP is read at the ecall. SYS_kill = 129 on both arches. */
static __attribute__((noinline)) void raise_with_canary(void)
{
    uintptr_t pid = (uintptr_t)my_pid, sp_c = 0;
#if defined(__riscv)
    __asm__ volatile(
        "mv s1, %[can]\n\t"
        "mv %[sp], sp\n\t"
        "sd %[sp], 0(%[gptr])\n\t" /* publish SP before the trap */
        "mv a0, %[pid]\n\t"
        "li a1, 10\n\t" /* SIGUSR1 */
        "li a7, 129\n\t" /* SYS_kill */
        "ecall\n\t"
        : [sp] "=r"(sp_c)
        : [can] "r"((uintptr_t)CANARY), [pid] "r"(pid),
          [gptr] "r"(&canary_sp_expected)
        : "s1", "a0", "a1", "a7", "memory");
#elif defined(__loongarch__)
    __asm__ volatile(
        "or $r23, $zero, %[can]\n\t"
        "or %[sp], $zero, $sp\n\t"
        "st.d %[sp], %[gptr], 0\n\t" /* publish SP before the trap */
        "or $a0, $zero, %[pid]\n\t"
        "li.w $a1, 10\n\t" /* SIGUSR1 */
        "li.w $a7, 129\n\t" /* SYS_kill */
        "syscall 0\n\t"
        : [sp] "=r"(sp_c)
        : [can] "r"((uintptr_t)CANARY), [pid] "r"(pid),
          [gptr] "r"(&canary_sp_expected)
        : "$r23", "$a0", "$a1", "$a7", "memory");
#else
#error "unsupported architecture"
#endif
    canary_sp_expected = sp_c;
}

/* ---- sub-test 3: mask-reraise ---- */

static volatile sig_atomic_t m_depth, m_max, m_count, m_rerais;

static void mask_handler(int sig)
{
    (void)sig;
    m_depth++;
    m_count++;
    if (m_depth > m_max)
        m_max = m_depth;
    if (m_depth > 16) {
        /* pathological unbounded recursion: fail cleanly */
        printf("SINFO test=mask-reraise status=FAIL "
               "detail=unbounded-recursion\n");
        fflush(stdout);
        _exit(90);
    }
    if (!m_rerais) {
        m_rerais = 1;
        kill(getpid(), SIGUSR1);
    }
    m_depth--;
}

static void install_handler(int sig, void (*h)(int))
{
    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = h;
    sigemptyset(&sa.sa_mask);
    sigaction(sig, &sa, NULL);
}

int main(void)
{
    printf("SINFO begin pid=%d\n", getpid());
    fflush(stdout);

    /* 1. fault-siginfo: SA_SIGINFO SIGSEGV from a deliberate fault */
    {
        char d[96];
        pid_t pid = fork();
        if (pid == 0) {
            fault_handled = 0;
            fault_ok = 0;
            fault_code = 0;
            install_siginfo_handler(SIGSEGV, fault_handler);
            if (sigsetjmp(fault_env, 1) == 0) {
                *(volatile unsigned long *)FAULT_ADDR = 1;
                _exit(78); /* store did not fault */
            }
            if (fault_handled != 1)
                _exit(79);
            if (!fault_ok)
                _exit(80 + fault_code);
            _exit(0);
        }
        int status = wait_bounded(pid);
        int ok = (status >= 0 && WIFEXITED(status) &&
                  WEXITSTATUS(status) == 0);
        status_text(status, d, sizeof(d));
        if (ok)
            snprintf(d, sizeof(d), "si/si_signo/si_code/si_addr/uc valid");
        report("fault-siginfo", ok, d);
    }

    /* 2. kill-canary: SA_SIGINFO SIGUSR1, handler returns (sigreturn) */
    {
        char d[96];
        pid_t pid = fork();
        if (pid == 0) {
            my_pid = getpid();
            my_uid = getuid();
            canary_handled = 0;
            canary_si_ok = 0;
            canary_uc_ok = 0;
            canary_pc_ok = 0;
            canary_sp_ok = 0;
            canary_reg_ok = 0;
            install_siginfo_handler(SIGUSR1, usr1_handler);
            raise_with_canary();
            printf("SINFO canary-diag handled=%d si=%d uc=%d pc=%d "
                   "sp=%d reg=%d pcv=%#lx spv=%#lx exp=%#lx\n",
                   (int)canary_handled, (int)canary_si_ok,
                   (int)canary_uc_ok, (int)canary_pc_ok,
                   (int)canary_sp_ok, (int)canary_reg_ok,
                   (unsigned long)canary_pc_seen,
                   (unsigned long)canary_sp_seen,
                   (unsigned long)canary_sp_expected);
            fflush(stdout);
            if (canary_handled != 1)
                _exit(81);
            if (!canary_si_ok)
                _exit(82);
            if (!canary_uc_ok)
                _exit(83);
            if (!canary_pc_ok)
                _exit(84);
            if (!canary_sp_ok)
                _exit(85);
            if (!canary_reg_ok)
                _exit(86);
            _exit(0); /* resumed after the ecall: sigreturn worked */
        }
        int status = wait_bounded(pid);
        int ok = (status >= 0 && WIFEXITED(status) &&
                  WEXITSTATUS(status) == 0);
        status_text(status, d, sizeof(d));
        if (ok)
            snprintf(d, sizeof(d),
                     "siginfo+pid/uid, ucontext pc/sp/canary, resume ok");
        report("kill-canary", ok, d);
    }

    /* 3. mask-reraise: current signal auto-blocked during the handler */
    {
        char d[96];
        pid_t pid = fork();
        if (pid == 0) {
            m_depth = 0;
            m_max = 0;
            m_count = 0;
            m_rerais = 0;
            install_handler(SIGUSR1, mask_handler);
            kill(getpid(), SIGUSR1);
            if (m_count != 2)
                _exit(82);
            if (m_max != 1)
                _exit(83); /* nested delivery: current signal not blocked */
            _exit(0);
        }
        int status = wait_bounded(pid);
        int ok = (status >= 0 && WIFEXITED(status) &&
                  WEXITSTATUS(status) == 0);
        status_text(status, d, sizeof(d));
        if (ok)
            snprintf(d, sizeof(d), "re-raise delivered after return, depth 1");
        report("mask-reraise", ok, d);
    }

    if (failures == 0) {
        printf("SINFO status=OK failures=0\n");
        fflush(stdout);
        return 0;
    }
    printf("SINFO status=FAIL failures=%d\n", failures);
    fflush(stdout);
    return 1;
}
