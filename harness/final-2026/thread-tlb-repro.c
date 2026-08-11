#define _GNU_SOURCE

#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <sched.h>
#include <sys/mman.h>
#include <pthread.h>
#include <unistd.h>

enum { WORKERS = 7, FILLER_PAGES = 64 };

static const uint64_t OLD_VALUE = UINT64_C(0x1111222233334444);
static const uint64_t NEW_VALUE = UINT64_C(0xaaaabbbbccccdddd);
static const uint64_t FILL_VALUE = UINT64_C(0x5555666677778888);

static volatile uint64_t *target;
static atomic_uint ready;
static atomic_uint stage;
static atomic_uint failures;

static void *worker(void *unused)
{
    (void)unused;
    if (*target != OLD_VALUE)
        atomic_fetch_add_explicit(&failures, 1, memory_order_relaxed);
    atomic_fetch_add_explicit(&ready, 1, memory_order_release);

    while (atomic_load_explicit(&stage, memory_order_acquire) == 0)
        __asm__ volatile("" ::: "memory");

    if (*target != NEW_VALUE)
        atomic_fetch_add_explicit(&failures, 1, memory_order_relaxed);
    return NULL;
}

int main(void)
{
    const size_t page_size = (size_t)sysconf(_SC_PAGESIZE);
    pthread_t threads[WORKERS];

    target = mmap(NULL, page_size, PROT_READ | PROT_WRITE,
                  MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (target == MAP_FAILED) {
        perror("initial mmap");
        return 2;
    }
    *target = OLD_VALUE;

    for (unsigned i = 0; i < WORKERS; ++i) {
        if (pthread_create(&threads[i], NULL, worker, NULL) != 0) {
            perror("pthread_create");
            return 2;
        }
    }

    while (atomic_load_explicit(&ready, memory_order_acquire) != WORKERS)
        sched_yield();

    void *old_target = (void *)target;
    if (munmap(old_target, page_size) != 0) {
        perror("munmap");
        return 2;
    }

    volatile uint64_t *filler = mmap(NULL, page_size * FILLER_PAGES,
                                     PROT_READ | PROT_WRITE,
                                     MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (filler == MAP_FAILED) {
        perror("filler mmap");
        return 2;
    }
    for (unsigned i = 0; i < FILLER_PAGES; ++i)
        filler[i * page_size / sizeof(*filler)] = FILL_VALUE;

    target = mmap(old_target, page_size, PROT_READ | PROT_WRITE,
                  MAP_PRIVATE | MAP_ANONYMOUS | MAP_FIXED, -1, 0);
    if (target == MAP_FAILED) {
        perror("replacement mmap");
        return 2;
    }
    *target = NEW_VALUE;
    atomic_store_explicit(&stage, 1, memory_order_release);

    for (unsigned i = 0; i < WORKERS; ++i)
        pthread_join(threads[i], NULL);

    const unsigned failed = atomic_load_explicit(&failures, memory_order_relaxed);
    printf("THREAD_TLB status=%s workers=%u failures=%u\n",
           failed == 0 ? "OK" : "FAIL", WORKERS, failed);
    return failed == 0 ? 0 : 1;
}
