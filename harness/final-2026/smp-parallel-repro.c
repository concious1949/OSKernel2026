#define _GNU_SOURCE

#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

enum { WORKERS = 8 };

static uint64_t burn(uint64_t iterations)
{
    uint64_t value = 0x9e3779b97f4a7c15ULL;

    for (uint64_t i = 0; i < iterations; ++i) {
        value = value * 6364136223846793005ULL + (i | 1ULL);
        __asm__ volatile("" : "+r"(value));
    }
    return value;
}

static int64_t monotonic_ns(void)
{
    struct timespec now;

    if (clock_gettime(CLOCK_MONOTONIC, &now) != 0) {
        perror("clock_gettime");
        exit(2);
    }
    return (int64_t)now.tv_sec * 1000000000LL + now.tv_nsec;
}

int main(void)
{
    uint64_t iterations = 1000000;
    uint64_t checksum = 0;
    int64_t single_ns;

    do {
        int64_t started = monotonic_ns();
        checksum ^= burn(iterations);
        single_ns = monotonic_ns() - started;
        if (single_ns < 250000000LL) {
            iterations *= 2;
        }
    } while (single_ns < 250000000LL && iterations <= (1ULL << 34));

    int64_t started = monotonic_ns();
    pid_t children[WORKERS];
    for (int i = 0; i < WORKERS; ++i) {
        children[i] = fork();
        if (children[i] < 0) {
            perror("fork");
            return 2;
        }
        if (children[i] == 0) {
            uint64_t child_checksum = burn(iterations);
            _exit(child_checksum == 0 ? 3 : 0);
        }
    }

    int children_ok = 1;
    for (int i = 0; i < WORKERS; ++i) {
        int status = 0;
        if (waitpid(children[i], &status, 0) != children[i] ||
            !WIFEXITED(status) || WEXITSTATUS(status) != 0) {
            children_ok = 0;
        }
    }
    int64_t parallel_ns = monotonic_ns() - started;
    int64_t ratio_x100 = single_ns > 0 ? parallel_ns * 100 / single_ns : 10000;
    int parallel_ok = children_ok && ratio_x100 <= 400;

    printf("SMP_PARALLEL status=%s workers=%d iterations=%llu "
           "single_ms=%lld parallel_ms=%lld ratio_x100=%lld checksum=%llu\n",
           parallel_ok ? "OK" : "FAIL", WORKERS,
           (unsigned long long)iterations,
           (long long)(single_ns / 1000000LL),
           (long long)(parallel_ns / 1000000LL),
           (long long)ratio_x100, (unsigned long long)checksum);
    return parallel_ok ? 0 : 1;
}
