// libm-fp-repro.c — libm/FPU contract on LoongArch.
//
// The C5 LA1 run shows rustc entering a SIGSEGV storm in libm
// (librustc_driver -> libm.so.6) right at the ax-posix-api compile stall.
// This focused contract exercises the same libm surface — float math under
// threads and signal handlers — to reproduce the crash as a deterministic
// RED on the C5 candidate.

#define _GNU_SOURCE
#include <errno.h>
#include <math.h>
#include <pthread.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static int fail_count = 0;
static volatile int stop_flag = 0;
static volatile int crashes = 0;

#define CHECK(cond, msg)                                                       \
    do {                                                                       \
        if (cond) {                                                            \
            printf("LIBM test=%s status=OK detail=%s\n", g_test, msg);         \
        } else {                                                               \
            printf("LIBM test=%s status=FAIL detail=%s errno=%d\n",            \
                   g_test, msg, errno);                                        \
            fail_count++;                                                      \
        }                                                                      \
    } while (0)

static const char *g_test = "?";

static void segv_handler(int sig) {
    (void)sig;
    crashes++;
    /* Do not return to the faulting context forever: longjmp-free bounded
     * handler that just counts and returns — like rustc's backtrace print. */
    _exit(3); /* a handler that cannot recover must terminate; rustc's
                 recovery loop is what spins. We terminate to make the RED
                 observable instead of an infinite loop. */
}

static double math_mix(int seed) {
    double acc = 0.0;
    for (int i = 1; i <= 64; i++) {
        double x = (seed + i) * 0.001;
        acc += sin(x) + cos(x * 1.3) + exp(x * 0.01) + pow(1.0 + x, 2.5) +
               sqrt(1.0 + x * x) + ldexp(x, 3) + fmod(x * 7.0, 1.0) +
               atan2(x, 1.0 + x);
    }
    return acc;
}

static void *worker(void *arg) {
    long seed = (long)arg;
    volatile double sink = 0.0;
    for (int i = 0; i < 20000 && !stop_flag; i++) {
        sink += math_mix((int)(seed + i));
        if ((i & 0x3ff) == 0) {
            sched_yield();
        }
    }
    /* Defeat dead-code elimination without touching sink's value
     * in a way the compiler can prove. */
    return (void *)(unsigned long)(sink > 1e300);
}

static void *signal_worker(void *arg) {
    (void)arg;
    volatile double sink = 0.0;
    for (int i = 0; i < 20000 && !stop_flag; i++) {
        sink += math_mix(i + 999);
        if ((i & 0xff) == 0) {
            kill(getpid(), SIGUSR1); /* force signal delivery mid-math */
            sched_yield();
        }
    }
    return (void *)(unsigned long)(sink > 1e300);
}

static void usr1_handler(int sig) {
    (void)sig;
    /* Minimal handler: just return. */
}

int main(void) {
    g_test = "libm-single";
    volatile double v = math_mix(1);
    CHECK(v > 0.0, "single-thread libm math ok");

    g_test = "libm-stack-depth";
    /* Deep recursion approximating rustc's deep frames (its SIGSEGV
     * backtrace printed a stack-size hint). */
    static void (*recurse)(int, double *);
    double sink = 0.0;
    void deep(int n, double *acc) {
        if (n <= 0) {
            *acc += math_mix(7);
            return;
        }
        double local = 0.0;
        deep(n - 1, &local);
        *acc += local * 1.000001;
    }
    recurse = 0;
    (void)recurse;
    deep(2000, &sink);
    CHECK(sink > 0.0, "deep recursion with libm ok");

    g_test = "libm-multithread";
    pthread_t t[8];
    for (int i = 0; i < 8; i++) {
        CHECK(pthread_create(&t[i], NULL, worker, (void *)(long)(i * 17)) == 0,
              "pthread_create");
    }
    for (int i = 0; i < 8; i++) {
        void *r = NULL;
        CHECK(pthread_join(t[i], &r) == 0, "pthread_join");
    }

    g_test = "libm-signal-midmath";
    signal(SIGUSR1, usr1_handler);
    if (signal(SIGSEGV, segv_handler) == SIG_ERR) {
        CHECK(0, "install segv handler");
        goto done;
    }
    pthread_t t2[4];
    for (int i = 0; i < 4; i++) {
        CHECK(pthread_create(&t2[i], NULL, signal_worker, NULL) == 0,
              "signal pthread_create");
    }
    for (int i = 0; i < 4; i++) {
        void *r = NULL;
        CHECK(pthread_join(t2[i], &r) == 0, "signal pthread_join");
    }
    CHECK(crashes == 0, "no SIGSEGV during libm + signals");

done:
    stop_flag = 1;
    printf("LIBM status=%s failures=%d\n", fail_count ? "FAIL" : "OK",
           fail_count);
    return fail_count ? 1 : 0;
}
