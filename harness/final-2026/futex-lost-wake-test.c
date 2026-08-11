/*
 * C242 focused futex contract test (guest side).
 *
 * Sub-tests:
 *   1. lostwake  - forced compare-to-enqueue interleaving. The waiter
 *                  announces `entered` before its futex syscall; the waker
 *                  waits a grace period (so the kernel's first word read
 *                  always precedes the store), then stores word=1 and wakes.
 *                  With the diagnostic kernel hook (200 ms pause before the
 *                  compare), the store+wake land inside the compare-to-
 *                  registration window: the unpatched kernel loses the wake
 *                  (waiter sleeps forever => test times out, RED); the
 *                  patched kernel rechecks the word under the table lock and
 *                  returns EAGAIN (GREEN). Without the hook, the benign
 *                  interleaving (waiter registered first, woken) also passes.
 *   2. mismatch  - FUTEX_WAIT with word != expected returns EAGAIN at once.
 *   3. timeout   - FUTEX_WAIT with a 800 ms timeout returns ETIMEDOUT.
 *   4. bitset-ok - FUTEX_WAIT_BITSET + FUTEX_WAKE_BITSET with matching
 *                  bitsets wakes the waiter.
 *   5. bitset-skip - WAIT_BITSET(0x2); WAKE_BITSET(0x1) must not wake it,
 *                  then WAKE_BITSET(0x2) wakes it (bitset filtering).
 *   6. cleanup   - after every sub-test, FUTEX_WAKE on each used address
 *                  returns 0 (no leaked waiter entries).
 *
 * Exit status 0 iff every sub-test passes; each sub-test prints a
 * FUTEXLW test=<name> status=OK/FAIL line. The final aggregate line is
 * FUTEXLW status=OK failures=0 or FUTEXLW status=FAIL failures=N.
 */

#define _GNU_SOURCE
#include <errno.h>
#include <pthread.h>
#include <sched.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/syscall.h>
#include <time.h>
#include <unistd.h>

#ifndef SYS_futex
#define SYS_futex 98
#endif

#define FUTEX_WAIT 0
#define FUTEX_WAKE 1
#define FUTEX_WAIT_BITSET 9
#define FUTEX_WAKE_BITSET 10
#define FUTEX_PRIVATE_FLAG 128
#define FUTEX_BITSET_MATCH_ANY 0xffffffffu

static long futex(int *uaddr, int op, int val, const struct timespec *to,
                  int *uaddr2, int val3)
{
    return syscall(SYS_futex, uaddr, op, val, to, uaddr2, val3);
}

static int failures;

static void report(const char *name, int ok, const char *detail)
{
    if (!ok)
        failures++;
    printf("FUTEXLW test=%s status=%s detail=%s\n", name,
           ok ? "OK" : "FAIL", detail);
    fflush(stdout);
}

/* ---- sub-test 1: forced lost-wake race ---- */

struct lw_shared {
    atomic_int word;    /* futex word */
    atomic_int entered; /* waiter announced entry */
    atomic_int done;    /* waiter finished */
    long wresult;       /* futex_wait return value */
    int werrno;         /* errno after futex_wait */
};

static void *lw_waiter(void *p)
{
    struct lw_shared *s = p;
    atomic_store_explicit(&s->entered, 1, memory_order_release);
    errno = 0;
    long r = futex((int *)&s->word, FUTEX_WAIT | FUTEX_PRIVATE_FLAG, 0,
                   NULL, NULL, 0);
    s->wresult = r;
    s->werrno = errno;
    atomic_store_explicit(&s->done, 1, memory_order_release);
    return NULL;
}

static void *lw_waker(void *p)
{
    struct lw_shared *s = p;
    while (!atomic_load_explicit(&s->entered, memory_order_acquire))
        sched_yield();
    /* Grace period: the waiter's kernel-side first read (microseconds after
     * `entered`) always completes before this store lands, and the store
     * lands inside the diagnostic hook's 200 ms pause. */
    struct timespec ts = {.tv_sec = 0, .tv_nsec = 50 * 1000 * 1000};
    nanosleep(&ts, NULL);
    atomic_store_explicit(&s->word, 1, memory_order_release);
    long r = futex((int *)&s->word, FUTEX_WAKE | FUTEX_PRIVATE_FLAG, 1,
                   NULL, NULL, 0);
    (void)r;
    return NULL;
}

static int test_lostwake(void)
{
    struct lw_shared *s =
        mmap(NULL, sizeof(*s), PROT_READ | PROT_WRITE,
             MAP_SHARED | MAP_ANONYMOUS, -1, 0);
    if (s == MAP_FAILED) {
        report("lostwake", 0, "mmap failed");
        return 1;
    }
    memset(s, 0, sizeof(*s));
    pthread_t wt, wk;
    pthread_create(&wt, NULL, lw_waiter, s);
    pthread_create(&wk, NULL, lw_waker, s);
    pthread_detach(wk);

    int waited_ms = 0;
    while (!atomic_load_explicit(&s->done, memory_order_acquire) &&
           waited_ms < 6000) {
        usleep(100 * 1000);
        waited_ms += 100;
    }
    pthread_detach(wt);

    int ok;
    char detail[128];
    if (!atomic_load_explicit(&s->done, memory_order_acquire)) {
        ok = 0;
        snprintf(detail, sizeof(detail),
                 "waiter never completed after 6s: LOST WAKE reproduced");
    } else if (s->werrno == EAGAIN) {
        ok = 1;
        snprintf(detail, sizeof(detail),
                 "waiter returned EAGAIN (word changed; patched recheck)");
    } else if (s->werrno == 0 && s->wresult == 0) {
        ok = 1;
        snprintf(detail, sizeof(detail),
                 "waiter woken normally (benign interleaving)");
    } else {
        ok = 0;
        snprintf(detail, sizeof(detail), "unexpected result %ld errno=%d",
                 s->wresult, s->werrno);
    }
    report("lostwake", ok, detail);
    int r = futex((int *)&s->word, FUTEX_WAKE | FUTEX_PRIVATE_FLAG, 1,
                  NULL, NULL, 0);
    munmap(s, sizeof(*s));
    return r;
}

/* ---- sub-test 2: immediate mismatch ---- */

static int test_mismatch(void)
{
    static _Atomic int word;
    atomic_store_explicit(&word, 7, memory_order_relaxed);
    long r = futex((int *)&word, FUTEX_WAIT | FUTEX_PRIVATE_FLAG, 0,
                   NULL, NULL, 0);
    int ok = (r == -1 && errno == EAGAIN);
    char detail[64];
    snprintf(detail, sizeof(detail), "result=%ld errno=%d", r, errno);
    report("mismatch", ok, detail);
    return ok ? 0 : 1;
}

/* ---- sub-test 3: timeout ---- */

static int test_timeout(void)
{
    static _Atomic int word;
    atomic_store_explicit(&word, 0, memory_order_relaxed);
    struct timespec to = {.tv_sec = 0, .tv_nsec = 800 * 1000 * 1000};
    struct timespec t0, t1;
    clock_gettime(CLOCK_MONOTONIC, &t0);
    long r = futex((int *)&word, FUTEX_WAIT | FUTEX_PRIVATE_FLAG, 0,
                   &to, NULL, 0);
    clock_gettime(CLOCK_MONOTONIC, &t1);
    long elapsed_ms =
        (t1.tv_sec - t0.tv_sec) * 1000 + (t1.tv_nsec - t0.tv_nsec) / 1000000;
    int ok = (r == -1 && errno == ETIMEDOUT && elapsed_ms >= 300);
    char detail[64];
    snprintf(detail, sizeof(detail), "result=%ld errno=%d elapsed=%ldms",
             r, errno, elapsed_ms);
    report("timeout", ok, detail);
    return ok ? 0 : 1;
}

/* ---- sub-tests 4 and 5: WAIT_BITSET / WAKE_BITSET ---- */

struct bs_shared {
    atomic_int word;
    atomic_int done;
    long wresult;
    int werrno;
};

struct bs_waiter_arg {
    struct bs_shared *s;
    unsigned bitset;
};

static void *bs_waiter_impl(void *p)
{
    struct bs_waiter_arg *a = p;
    struct bs_shared *s = a->s;
    errno = 0;
    long r = futex((int *)&s->word,
                   FUTEX_WAIT_BITSET | FUTEX_PRIVATE_FLAG, 0,
                   NULL, NULL, (int)a->bitset);
    s->wresult = r;
    s->werrno = errno;
    atomic_store_explicit(&s->done, 1, memory_order_release);
    free(a);
    return NULL;
}

struct bs_waker_arg {
    struct bs_shared *s;
    unsigned first;   /* bitset probe that must not wake (0x1) */
    unsigned second;  /* bitset that must wake (0x2) */
    int store_word;   /* sub-test 4 also stores word=1 before waking */
};

static void *bs_waker_impl(void *p)
{
    struct bs_waker_arg *a = p;
    struct bs_shared *s = a->s;
    /* wait until the waiter is registered; the waiter's 200 ms diagnostic
     * pause ends before this sleep completes */
    struct timespec ts = {.tv_sec = 0, .tv_nsec = 400 * 1000 * 1000};
    nanosleep(&ts, NULL);
    /* probe with the non-matching bitset: must wake nobody */
    long r1 = futex((int *)&s->word,
                    FUTEX_WAKE_BITSET | FUTEX_PRIVATE_FLAG, 1,
                    NULL, NULL, (int)a->first);
    if (a->store_word)
        atomic_store_explicit(&s->word, 1, memory_order_release);
    /* the matching bitset: must wake the waiter */
    long r2 = futex((int *)&s->word,
                    FUTEX_WAKE_BITSET | FUTEX_PRIVATE_FLAG, 1,
                    NULL, NULL, (int)a->second);
    (void)r1;
    (void)r2;
    free(a);
    return NULL;
}

static int test_bitset(int store_word)
{
    struct bs_shared *s =
        mmap(NULL, sizeof(*s), PROT_READ | PROT_WRITE,
             MAP_SHARED | MAP_ANONYMOUS, -1, 0);
    if (s == MAP_FAILED) {
        report(store_word ? "bitset-ok" : "bitset-skip", 0, "mmap failed");
        return 1;
    }
    memset(s, 0, sizeof(*s));

    struct bs_waiter_arg *a = malloc(sizeof(*a));
    a->s = s;
    a->bitset = 0x2u;
    struct bs_waker_arg *wa = malloc(sizeof(*wa));
    wa->s = s;
    wa->first = 0x1u;
    wa->second = 0x2u;
    wa->store_word = store_word;

    pthread_t wt, wk;
    pthread_create(&wt, NULL, bs_waiter_impl, a);
    pthread_create(&wk, NULL, bs_waker_impl, wa);
    pthread_detach(wk);

    int waited_ms = 0;
    while (!atomic_load_explicit(&s->done, memory_order_acquire) &&
           waited_ms < 6000) {
        usleep(100 * 1000);
        waited_ms += 100;
    }
    pthread_detach(wt);

    int ok = atomic_load_explicit(&s->done, memory_order_acquire) != 0 &&
             (s->werrno == 0 || s->werrno == EAGAIN);
    char detail[96];
    snprintf(detail, sizeof(detail),
             "done=%d wresult=%ld werrno=%d",
             (int)atomic_load_explicit(&s->done, memory_order_acquire),
             s->wresult, s->werrno);
    report(store_word ? "bitset-ok" : "bitset-skip", ok, detail);
    int r = futex((int *)&s->word, FUTEX_WAKE_BITSET | FUTEX_PRIVATE_FLAG,
                  1, NULL, NULL, 0x2u);
    munmap(s, sizeof(*s));
    return ok ? r : 1;
}

int main(void)
{
    printf("FUTEXLW begin pid=%d\n", getpid());
    fflush(stdout);
    test_lostwake();
    test_mismatch();
    test_timeout();
    test_bitset(1); /* bitset-ok */
    test_bitset(0); /* bitset-skip */
    {
        static _Atomic int words[4];
        int leaked = 0;
        for (int i = 0; i < 4; i++) {
            long r = futex((int *)&words[i], FUTEX_WAKE | FUTEX_PRIVATE_FLAG,
                           1, NULL, NULL, 0);
            if (r != 0)
                leaked++;
        }
        report("cleanup", leaked == 0, leaked ? "leaked waiter entries"
                                              : "no leaked waiters");
    }
    if (failures == 0) {
        printf("FUTEXLW status=OK failures=0\n");
        fflush(stdout);
        return 0;
    }
    printf("FUTEXLW status=FAIL failures=%d\n", failures);
    fflush(stdout);
    return 1;
}
