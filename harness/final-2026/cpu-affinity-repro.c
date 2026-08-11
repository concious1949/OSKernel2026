#define _GNU_SOURCE

#include <errno.h>
#include <sched.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/syscall.h>
#include <unistd.h>

static int count_cpuinfo_processors(void) {
    FILE *file = fopen("/proc/cpuinfo", "r");
    if (file == NULL) {
        perror("fopen /proc/cpuinfo");
        return -1;
    }

    int count = 0;
    char line[256];
    while (fgets(line, sizeof(line), file) != NULL) {
        if (strncmp(line, "processor", strlen("processor")) == 0) {
            ++count;
        }
    }
    fclose(file);
    return count;
}

int main(int argc, char **argv) {
    const int expected = argc > 1 ? atoi(argv[1]) : 8;
    cpu_set_t affinity;
    CPU_ZERO(&affinity);
    if (sched_getaffinity(0, sizeof(affinity), &affinity) != 0) {
        perror("sched_getaffinity");
        return 1;
    }

    const int affinity_count = CPU_COUNT(&affinity);
    if (affinity_count != expected) {
        fprintf(stderr, "affinity count=%d expected=%d\n", affinity_count, expected);
        return 2;
    }

    uint64_t raw_mask = 0;
    errno = 0;
    const long raw_bytes = syscall(SYS_sched_getaffinity, 0, sizeof(raw_mask), &raw_mask);
    if (raw_bytes != (long)sizeof(raw_mask)) {
        fprintf(stderr, "raw sched_getaffinity bytes=%ld errno=%d\n", raw_bytes, errno);
        return 3;
    }

    const uint64_t expected_mask = expected == 64 ? UINT64_MAX : ((UINT64_C(1) << expected) - 1);
    if (raw_mask != expected_mask) {
        fprintf(stderr, "raw mask=%#llx expected=%#llx\n",
                (unsigned long long)raw_mask, (unsigned long long)expected_mask);
        return 4;
    }

    unsigned char undersized = 0;
    errno = 0;
    if (syscall(SYS_sched_getaffinity, 0, sizeof(undersized), &undersized) != -1 ||
        errno != EINVAL) {
        fprintf(stderr, "undersized mask did not fail with EINVAL: errno=%d\n", errno);
        return 5;
    }

    const int cpuinfo_count = count_cpuinfo_processors();
    if (cpuinfo_count != expected) {
        fprintf(stderr, "cpuinfo count=%d expected=%d\n", cpuinfo_count, expected);
        return 6;
    }

    printf("CPU_AFFINITY status=OK cpus=%d raw_bytes=%ld mask=%#llx cpuinfo=%d\n",
           affinity_count, raw_bytes, (unsigned long long)raw_mask, cpuinfo_count);
    return 0;
}
