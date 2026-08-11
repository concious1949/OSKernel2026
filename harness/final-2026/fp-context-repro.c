#include <stdint.h>
#include <stdio.h>
#include <sys/wait.h>
#include <unistd.h>

enum { WORKERS = 24 };

static int check_fp_context(unsigned worker)
{
    const uint64_t base = UINT64_C(0x3ff0000000000000)
                        ^ ((uint64_t)(worker + 1) << 36);
    const uint64_t p0 = base ^ UINT64_C(0x0011223344556677);
    const uint64_t p1 = base ^ UINT64_C(0x1021324354657687);
    const uint64_t p2 = base ^ UINT64_C(0x2031425364758697);
    const uint64_t p3 = base ^ UINT64_C(0x30415263748596a7);
    const uint64_t p4 = base ^ UINT64_C(0x405162738495a6b7);
    const uint64_t p5 = base ^ UINT64_C(0x5061728394a5b6c7);
    const uint64_t p6 = base ^ UINT64_C(0x60718293a4b5c6d7);
    const uint64_t p7 = base ^ UINT64_C(0x708192a3b4c5d6e7);
    uint64_t r0, r1, r2, r3, r4, r5, r6, r7;
    volatile uint64_t burn = worker + 1;

    __asm__ volatile(
        "movgr2fr.d $f0, %0\n\t"
        "movgr2fr.d $f1, %1\n\t"
        "movgr2fr.d $f2, %2\n\t"
        "movgr2fr.d $f3, %3\n\t"
        "movgr2fr.d $f4, %4\n\t"
        "movgr2fr.d $f5, %5\n\t"
        "movgr2fr.d $f6, %6\n\t"
        "movgr2fr.d $f7, %7"
        :
        : "r"(p0), "r"(p1), "r"(p2), "r"(p3),
          "r"(p4), "r"(p5), "r"(p6), "r"(p7)
        : "memory");

    for (uint64_t i = 0; i < UINT64_C(150000000); ++i)
        burn = (burn * UINT64_C(6364136223846793005)) + i + 1;

    __asm__ volatile(
        "movfr2gr.d %0, $f0\n\t"
        "movfr2gr.d %1, $f1\n\t"
        "movfr2gr.d %2, $f2\n\t"
        "movfr2gr.d %3, $f3\n\t"
        "movfr2gr.d %4, $f4\n\t"
        "movfr2gr.d %5, $f5\n\t"
        "movfr2gr.d %6, $f6\n\t"
        "movfr2gr.d %7, $f7"
        : "=r"(r0), "=r"(r1), "=r"(r2), "=r"(r3),
          "=r"(r4), "=r"(r5), "=r"(r6), "=r"(r7)
        :
        : "memory");

    (void)burn;
    return r0 == p0 && r1 == p1 && r2 == p2 && r3 == p3
        && r4 == p4 && r5 == p5 && r6 == p6 && r7 == p7;
}

int main(void)
{
    unsigned failures = 0;

    for (unsigned i = 0; i < WORKERS; ++i) {
        pid_t pid = fork();
        if (pid < 0) {
            perror("fork");
            return 2;
        }
        if (pid == 0)
            _exit(check_fp_context(i) ? 0 : 1);
    }

    for (unsigned i = 0; i < WORKERS; ++i) {
        int status = 0;
        if (wait(&status) < 0 || !WIFEXITED(status) || WEXITSTATUS(status) != 0)
            ++failures;
    }

    printf("FP_CONTEXT status=%s workers=%u failures=%u\n",
           failures == 0 ? "OK" : "FAIL", WORKERS, failures);
    return failures == 0 ? 0 : 1;
}
