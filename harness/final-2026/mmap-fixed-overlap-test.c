/*
 * C14 pivot: MemSet::sub_area MAP_FIXED-overlap removal focused repro
 * (guest side).
 *
 * Deterministic user-VM repro of the LA rustc SIGSEGV storm root cause
 * (review_packets/2026-08-14-la-sigsegv-capture/): rustc's arena allocator
 * released a 3.5 MiB chunk with mmap(PROT_NONE, MAP_FIXED), immediately
 * re-mapped a shifted RW range overlapping it, and the following write
 * faulted vma-permission-denied because the kernel's VMA set still held the
 * full stale PROT_NONE VMA — MemSet::sub_area walks a NOT-sorted-by-start
 * list and breaks at the first area with start >= end (memset.rs:251-252),
 * never visiting the appended stale VMA; the fault-time lookup
 * (user/mod.rs iter().find) then matches the stale VMA first.
 *
 * All addresses are above MAP_AREA_START (mm.rs:17, 0x2_0000_0000) and
 * below the loader/exec mappings, so they are free and arch-identical on
 * RV64 and LA64.
 *
 * Subtests (each prints MMOVL test=<name> status=OK/FAIL detail=...; final
 * line MMOVL status=OK failures=0 | MMOVL status=FAIL failures=N):
 *   1. stale-vma-shadow — the OJ L52679 shape, in the append order that
 *      reproduces the walk break:
 *        (a) RW FIXED [A-0xc000, A)          (X: first overlap of the range)
 *        (b) RW FIXED [BRK, BRK+0x10000), BRK = A+0x600000
 *            (the in-order area with start >= the final range's end that
 *            the current walk breaks at; OUTSIDE the PROT_NONE range so
 *            the release's own sub_area cannot remove it)
 *        (c) PROT_NONE FIXED [A, A+0x384000) (the release — appended at the
 *            list end; its own sub_area finds no overlap because (a) ends
 *            exactly at A and (b) is above; trips the fix's tail rule)
 *        (d) RW FIXED [A-0xc000, A+0x204000) (the re-mapped RW range)
 *      then write A+0x2000, which must succeed.  Pre-fix: sub_area removes
 *      X, breaks at (b), never visits the appended stale PROT_NONE VMA; the
 *      write faults with [first-fault] reason=vma-permission-denied on the
 *      FULL stale VMA [A, A+0x384000) (serial-identical to the OJ capture:
 *      same 0x384000 length, first-match lookup user/mod.rs).  Fixed: the
 *      entry re-sort lets the walk head-cut the PROT_NONE area, leaving
 *      [A+0x204000, A+0x384000) PROT_NONE, and the write resolves.
 *      (The plan's original blocker geometry self-heals on the pre-fix
 *      kernel: an in-range blocker is removed by the release's own
 *      sub_area, and the probe's linear fallback then reaches the stale
 *      VMA — the OJ walk break needs the breaker OUTSIDE the release
 *      range, above the final range's end.)
 *   2. exact-start-replacement — RW FIXED over an exact-start RW mapping;
 *      the whole new range must be writable.
 *   3. multi-overlap-sweep — three adjacent PROT_NONE [D_i, D_i+0x80000);
 *      one RW FIXED covering parts of D1 and D2; writes inside the RW range
 *      OK, untouched PROT_NONE parts still fault (negative controls, no
 *      over-deletion).
 *   4. prot-none-faults — fresh PROT_NONE + write -> SIGSEGV expected.
 *   5. stress-repeat — subtest 1 x 50 (repeated re-sorts + allocation on
 *      the fixed kernel).
 *
 * The SIGSEGV handler records si_addr and siglongjmps out of the guarded
 * write: returning into the faulting instruction would re-fault forever
 * (the rustc storm shape), so every faulting-capable write is bracketed by
 * sigsetjmp/siglongjmp.
 *
 * Exit status 0 iff every subtest passes.
 */

#define _GNU_SOURCE
#include <errno.h>
#include <setjmp.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

#define PAGE 4096
#define MAPF (MAP_PRIVATE | MAP_ANONYMOUS | MAP_FIXED)

#define A 0x200001000ULL          /* base: above MAP_AREA_START */
#define BRK (A + 0x600000ULL)     /* walk breaker: start >= final range end,
                                     outside the PROT_NONE range */
#define C 0x200700000ULL          /* exact-start-replacement */
#define D0 0x200800000ULL         /* multi-overlap sweep */
#define D1 (D0 + 0x80000ULL)
#define D2 (D1 + 0x80000ULL)
#define F (D1 + 0x20000ULL)       /* RW [F, F+0xA0000) covers D1 tail + D2 head */
#define G 0x200A00000ULL          /* prot-none-faults */

static int failures;

static void report(const char *name, int ok, const char *detail)
{
    if (!ok)
        failures++;
    printf("MMOVL test=%s status=%s detail=%s\n", name,
           ok ? "OK" : "FAIL", detail);
    fflush(stdout);
}

/* ---- SIGSEGV guard ------------------------------------------------ */

static volatile sig_atomic_t in_guard;
static volatile sig_atomic_t fault_count;
static volatile unsigned long fault_va;
static sigjmp_buf guard_jmp;

static void on_segv(int sig, siginfo_t *si, void *ctx)
{
    (void)sig;
    (void)ctx;
    fault_va = (unsigned long)si->si_addr;
    fault_count++;
    if (in_guard)
        siglongjmp(guard_jmp, 1);
    /* Unguarded fault: must not return into the faulting instruction (it
     * would re-fault forever). Terminate to keep the serial clean. */
    fprintf(stderr, "MMOVL handler=UNGUARDED va=%#lx\n", fault_va);
    _exit(128 + sig);
}

/* Write under the SIGSEGV guard. Returns 0 if the write completed without
 * faulting, 1 if it faulted (siglongjmp taken), -1 on setjmp failure. */
static int guarded_write(volatile unsigned char *p, unsigned char v)
{
    fault_count = 0;
    fault_va = 0;
    in_guard = 1;
    if (sigsetjmp(guard_jmp, 1) == 0) {
        *p = v;
        in_guard = 0;
        return 0;
    }
    in_guard = 0;
    return fault_count > 0 ? 1 : -1;
}

static int map_fixed(unsigned long addr, unsigned long len, int prot)
{
    return mmap((void *)addr, len, prot, MAPF, -1, 0) == (void *)addr ? 0 : -1;
}

/* ---- sub-tests ---------------------------------------------------- */

/* Subtest 1 body (shared with stress-repeat). Returns 0 on success. */
static int stale_vma_shadow_round(void)
{
    if (map_fixed(A - 0xc000, 0xc000, PROT_READ | PROT_WRITE) != 0)
        return 1;
    if (map_fixed(BRK, 0x10000, PROT_READ | PROT_WRITE) != 0)
        return 1;
    if (map_fixed(A, 0x384000, PROT_NONE) != 0)
        return 1;
    if (map_fixed(A - 0xc000, 0x204000, PROT_READ | PROT_WRITE) != 0)
        return 1;
    return guarded_write((volatile unsigned char *)(A + 0x2000), 0x5A);
}

static void test_stale_vma_shadow(void)
{
    char d[160];
    int rc = stale_vma_shadow_round();
    int ok = (rc == 0);
    snprintf(d, sizeof(d), "rc=%d va=%#lx", rc, fault_va);
    report("stale-vma-shadow", ok, d);
}

static void test_exact_start_replacement(void)
{
    char d[160];
    int bad = 0;
    if (map_fixed(C, 0x10000, PROT_READ | PROT_WRITE) != 0 ||
        map_fixed(C, 0x20000, PROT_READ | PROT_WRITE) != 0) {
        report("exact-start-replacement", 0, "map failed");
        return;
    }
    if (guarded_write((volatile unsigned char *)(C + 0x1000), 0x5A) != 0)
        bad++;
    if (guarded_write((volatile unsigned char *)(C + 0x18000), 0xA5) != 0)
        bad++;
    snprintf(d, sizeof(d), "bad=%d va=%#lx", bad, fault_va);
    report("exact-start-replacement", bad == 0, d);
}

static void test_multi_overlap_sweep(void)
{
    char d[160];
    int bad = 0;
    if (map_fixed(D0, 0x80000, PROT_NONE) != 0 ||
        map_fixed(D1, 0x80000, PROT_NONE) != 0 ||
        map_fixed(D2, 0x80000, PROT_NONE) != 0 ||
        map_fixed(F, 0xA0000, PROT_READ | PROT_WRITE) != 0) {
        report("multi-overlap-sweep", 0, "map failed");
        return;
    }
    /* inside the RW FIXED range (D1 tail / D2 head) */
    if (guarded_write((volatile unsigned char *)(F + 0x1000), 0x11) != 0)
        bad++;
    if (guarded_write((volatile unsigned char *)(F + 0x90000), 0x22) != 0)
        bad++;
    /* negative controls: untouched PROT_NONE parts must still fault */
    if (guarded_write((volatile unsigned char *)(D0 + 0x1000), 0x33) != 1 ||
        fault_va != D0 + 0x1000)
        bad++;
    if (guarded_write((volatile unsigned char *)(D1 + 0x1000), 0x44) != 1 ||
        fault_va != D1 + 0x1000)
        bad++;
    snprintf(d, sizeof(d), "bad=%d va=%#lx", bad, fault_va);
    report("multi-overlap-sweep", bad == 0, d);
}

static void test_prot_none_faults(void)
{
    char d[160];
    if (map_fixed(G, 0x10000, PROT_NONE) != 0) {
        report("prot-none-faults", 0, "map failed");
        return;
    }
    int n = guarded_write((volatile unsigned char *)(G + 0x1000), 0x55);
    int ok = (n == 1 && fault_va == G + 0x1000);
    snprintf(d, sizeof(d), "faults=%d va=%#lx", n, fault_va);
    report("prot-none-faults", ok, d);
}

static void test_stress_repeat(void)
{
    char d[160];
    int rounds = 50, first_bad = -1;
    for (int i = 0; i < rounds; i++) {
        if (stale_vma_shadow_round() != 0 && first_bad < 0)
            first_bad = i + 1;
    }
    snprintf(d, sizeof(d), "rounds=%d first_bad=%d", rounds, first_bad);
    report("stress-repeat", first_bad < 0, d);
}

int main(void)
{
    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_sigaction = on_segv;
    sa.sa_flags = SA_SIGINFO;
    if (sigaction(SIGSEGV, &sa, NULL) != 0) {
        printf("MMOVL setup=FAIL detail=sigaction errno=%d\n", errno);
        return 1;
    }
    printf("MMOVL begin base=%#lx\n", (unsigned long)A);
    test_stale_vma_shadow();
    test_exact_start_replacement();
    test_multi_overlap_sweep();
    test_prot_none_faults();
    test_stress_repeat();
    printf("MMOVL status=%s failures=%d\n", failures ? "FAIL" : "OK", failures);
    return failures ? 1 : 0;
}
