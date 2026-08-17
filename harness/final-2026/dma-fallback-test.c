/*
 * C9 focused virtio-blk per-page fallback contract test (guest side).
 *
 * Forces the C239 bounce fallback in kvirtio's read_blocks/write_blocks:
 * `C239Bounce::try_new(len)` must fail for every multi-page request so the
 * per-page chunking path runs, then verifies per-sector correctness, the
 * file tail, and the RAM guard.
 *
 * How the fallback is forced deterministically: the frame allocator
 * (`frame_alloc_much`) needs a contiguous run of `ceil(len/PAGE_SIZE)` free
 * The test consumes nearly all free memory and then munmaps every other
 * page of what it kept, so every free frame is isolated between allocated
 * frames — no 2-page run exists anywhere, while single frames stay
 * plentiful. The big bounce therefore fails and every multi-page block
 * request takes the fallback. The existing C239 test does NOT reach the
 * fallback (its filler pattern leaves long free runs), which is why the
 * sector-id defect (advancing the virtio sector id by offset/PAGE_SIZE
 * instead of offset/SECTOR_SIZE) was invisible there.
 *
 * Sub-tests (each prints DMAFB test=<name> status=OK/FAIL detail=...):
 *   1. write-fallback - one 256 KiB write through the forced fallback with
 *      a deterministic per-byte pattern; read back with small (safe)
 *      single-page reads and verify every 512-byte sector.
 *   2. read-fallback - file written with small safe writes, then read back
 *      with one 256 KiB buffer through the forced fallback; verify every
 *      sector.
 *   3. tail - a request of 5 KiB + 100 B appended through the forced
 *      fallback (last chunk is a partial sector and a partial page);
 *      verify the whole file, including the final 100-byte tail, per
 *      sector and byte-exact at the tail.
 *   4. guards - every filler frame stays byte-intact after the fallback
 *      operations (the fallback must never DMA past one page).
 *
 * Exit status 0 iff every sub-test passes; final line:
 * DMAFB status=OK failures=0 | DMAFB status=FAIL failures=N.
 */

#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/sysinfo.h>
#include <unistd.h>

#define PATH_F "/work/dma-fallback-test.bin"
#define BIG  (256 * 1024)
#define TAIL (5 * 1024 + 100)
#define PAGE 4096
#define SECTOR 512
#define NPAGES (BIG / PAGE)
#define FILLER_PER_PAGE 3

static int failures;

static void report(const char *name, int ok, const char *detail)
{
    if (!ok)
        failures++;
    printf("DMAFB test=%s status=%s detail=%s\n", name,
           ok ? "OK" : "FAIL", detail);
    fflush(stdout);
}

static uint8_t pat(size_t i)
{
    return (uint8_t)((i * 31u + 7u) & 0xffu);
}

static void fill_pattern(uint8_t *buf, size_t len, size_t base)
{
    for (size_t i = 0; i < len; i++)
        buf[i] = pat(base + i);
}

/* First mismatching byte, or len. Scans per 512-byte sector so the report
 * names the first bad sector. */
static size_t first_bad(const uint8_t *buf, size_t len, size_t base)
{
    for (size_t s = 0; s < len; s += SECTOR) {
        size_t e = s + SECTOR < len ? s + SECTOR : len;
        for (size_t i = s; i < e; i++)
            if (buf[i] != pat(base + i))
                return s;
    }
    return len;
}

/* Build a virtually contiguous, PHYSICALLY SCATTERED buffer (C239 style):
 * every buffer page followed by FILLER_PER_PAGE filler frames that stay
 * alive until destroy_scattered. The fallback chunking keys off the
 * caller's physical page boundaries, so the scatter must be real. */
static uint8_t *make_scattered(size_t len, uint8_t ***fillers)
{
    uint8_t *base = mmap(NULL, len, PROT_NONE,
                         MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (base == MAP_FAILED)
        return MAP_FAILED;
    /* ceil(len / PAGE): a non-page-aligned len (TAIL = 5220) spans two
     * pages; both must be made RW, or the second stays PROT_NONE and the
     * test SIGSEGVs on its own buffer (run36zk). */
    int npages = (int)((len + PAGE - 1) / PAGE);
    uint8_t **fs = calloc((size_t)npages * FILLER_PER_PAGE, sizeof(*fs));
    if (!fs)
        return MAP_FAILED;
    int f = 0;
    for (int i = 0; i < npages; i++) {
        void *p = mmap(base + i * PAGE, PAGE, PROT_READ | PROT_WRITE,
                       MAP_PRIVATE | MAP_ANONYMOUS | MAP_FIXED, -1, 0);
        if (p != base + i * PAGE) {
            report("setup", 0, "MAP_FIXED failed");
            return MAP_FAILED;
        }
        ((volatile uint8_t *)p)[0] = 0; /* force the frame now */
        for (int j = 0; j < FILLER_PER_PAGE; j++) {
            void *filler = mmap(NULL, PAGE, PROT_READ | PROT_WRITE,
                                MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
            if (filler == MAP_FAILED) {
                report("setup", 0, "filler mmap failed");
                return MAP_FAILED;
            }
            ((volatile uint8_t *)filler)[0] = 0; /* force the frame now */
            fs[f++] = filler;
        }
    }
    *fillers = fs;
    return base;
}

static void destroy_scattered(uint8_t *base, size_t len, uint8_t **fillers)
{
    /* ceil(len / PAGE): a non-page-aligned len (TAIL = 5220) spans two
     * pages; both must be made RW, or the second stays PROT_NONE and the
     * test SIGSEGVs on its own buffer (run36zk). */
    int npages = (int)((len + PAGE - 1) / PAGE);
    for (int i = 0; i < npages * FILLER_PER_PAGE; i++)
        if (fillers[i])
            munmap(fillers[i], PAGE);
    free(fillers);
    munmap(base, len);
}

/* ---- frame allocator fragmentation ------------------------------- */

#define MARGIN (64u * 1024 * 1024)
#define ROUND_CAP ((size_t)4 * 1024 * 1024 * 1024) /* must exceed uint32 */
#define STOP_EXTRA (16u * 1024 * 1024)

static size_t free_bytes(void)
{
    struct sysinfo si;
    if (sysinfo(&si) != 0)
        return 0;
    /* This kernel's sysinfo reports freeram in PAGES with mem_unit=1
     * (empirically 524288 = 2 GiB), so convert pages -> bytes directly. */
    return (size_t)si.freeram * PAGE;
}

/* Consume nearly all free frames, then munmap every other page so every
 * remaining free frame is isolated between allocated frames. Prints the
 * fragmentation stats; returns 0 on success. */
static int fragment_allocator(void)
{
    size_t rounds = 0, pages_faulted = 0, pages_freed = 0;
    for (;;) {
        size_t free_now = free_bytes();
        if (free_now <= MARGIN + STOP_EXTRA)
            break;
        size_t round = free_now - MARGIN;
        if (round > ROUND_CAP)
            round = ROUND_CAP;
        round &= ~(size_t)(PAGE - 1);
        if (round < PAGE)
            break;
        uint8_t *p = mmap(NULL, round, PROT_READ | PROT_WRITE,
                          MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
        if (p == MAP_FAILED) {
            printf("DMAFB setup=FRAG detail=mmap-failed rounds=%zu\n", rounds);
            return -1;
        }
        size_t n = round / PAGE;
        for (size_t i = 0; i < n; i++) /* fault every page: take a frame */
            p[i * PAGE] = 0;
        pages_faulted += n;
        for (size_t i = 1; i < n; i += 2) /* free every other frame */
            if (munmap(p + i * PAGE, PAGE) != 0) {
                printf("DMAFB setup=FRAG detail=munmap-failed rounds=%zu\n", rounds);
                return -1;
            }
        pages_freed += n / 2;
        rounds++;
    }
    /* Let the 200 ms quarantine drain so freed frames are really free. */
    usleep(400 * 1000);
    printf("DMAFB setup=FRAG detail=rounds=%zu faulted=%zu freed=%zu free_after=%zu\n",
           rounds, pages_faulted, pages_freed, free_bytes());
    if (rounds == 0) {
        printf("DMAFB setup=FRAG detail=no-rounds\n");
        return -1;
    }
    return 0;
}

/* ---- sub-tests ---------------------------------------------------- */

/* safe small write: single-page chunks, never enters the fallback */
static int write_small(const char *path, const uint8_t *data, size_t len)
{
    int fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0600);
    if (fd < 0)
        return -1;
    size_t off = 0;
    while (off < len) {
        size_t chunk = len - off < PAGE ? len - off : PAGE;
        if (write(fd, data + off, chunk) != (ssize_t)chunk) {
            close(fd);
            return -1;
        }
        off += chunk;
    }
    close(fd);
    return 0;
}

/* verify a file with small (safe, non-fallback) reads, per sector */
static int verify_file_small(const char *path, size_t len, size_t base)
{
    static uint8_t page[PAGE];
    int fd = open(path, O_RDONLY);
    if (fd < 0)
        return -1;
    size_t off = 0, first = len;
    while (off < len) {
        size_t chunk = len - off < PAGE ? len - off : PAGE;
        if (read(fd, page, chunk) != (ssize_t)chunk) {
            close(fd);
            return -1;
        }
        for (size_t i = 0; i < chunk; i++)
            if (page[i] != pat(base + off + i)) {
                if (first == len)
                    first = (off + i) & ~(SECTOR - 1);
                break;
            }
        off += chunk;
    }
    close(fd);
    return (int)(first == len ? len : first);
}

static int test_write_fallback(void)
{
    char d[160];
    uint8_t **fillers;
    uint8_t *wb = make_scattered(BIG, &fillers);
    if (wb == MAP_FAILED) {
        report("write-fallback", 0, "buffer construction failed");
        return 1;
    }
    fill_pattern(wb, BIG, 0);
    int fd = open(PATH_F, O_WRONLY | O_CREAT | O_TRUNC, 0600);
    if (fd < 0) {
        report("write-fallback", 0, "open failed");
        destroy_scattered(wb, BIG, fillers);
        return 1;
    }
    ssize_t n = write(fd, wb, BIG);
    close(fd);
    if (n != BIG) {
        report("write-fallback", 0, "big write short");
        destroy_scattered(wb, BIG, fillers);
        return 1;
    }
    long first = verify_file_small(PATH_F, BIG, 0);
    int ok = (first == (long)BIG);
    snprintf(d, sizeof(d), "first_bad_sector=%ld tail_ok=%d", first < 0 ? -1 : first / SECTOR,
             (int)(first < 0 ? 0 : (first >= (long)BIG ? 1 : 0)));
    report("write-fallback", ok, d);
    destroy_scattered(wb, BIG, fillers);
    return ok ? 0 : 1;
}

static int test_read_fallback(void)
{
    char d[160];
    uint8_t *small = malloc(BIG);
    if (!small) {
        report("read-fallback", 0, "small buffer alloc failed");
        return 1;
    }
    fill_pattern(small, BIG, 0);
    if (write_small(PATH_F, small, BIG) != 0) {
        report("read-fallback", 0, "small write failed");
        free(small);
        return 1;
    }
    uint8_t **fillers;
    uint8_t *rb = make_scattered(BIG, &fillers);
    if (rb == MAP_FAILED) {
        report("read-fallback", 0, "buffer construction failed");
        free(small);
        return 1;
    }
    memset(rb, 0xAB, BIG);
    int fd = open(PATH_F, O_RDONLY);
    if (fd < 0) {
        report("read-fallback", 0, "reopen failed");
        free(small);
        destroy_scattered(rb, BIG, fillers);
        return 1;
    }
    ssize_t n = read(fd, rb, BIG);
    close(fd);
    if (n != BIG) {
        report("read-fallback", 0, "big read short");
        free(small);
        destroy_scattered(rb, BIG, fillers);
        return 1;
    }
    size_t bad = first_bad(rb, BIG, 0);
    int ok = (bad == BIG);
    snprintf(d, sizeof(d), "first_bad_sector=%zu sector0=%d tail=%d", bad / SECTOR,
             (int)(rb[0] == pat(0)), (int)(rb[BIG - 1] == pat(BIG - 1)));
    report("read-fallback", ok, d);
    free(small);
    destroy_scattered(rb, BIG, fillers);
    return ok ? 0 : 1;
}

static int test_tail(void)
{
    char d[160];
    size_t total = BIG + TAIL;
    uint8_t *small = malloc(total);
    if (!small) {
        report("tail", 0, "buffer alloc failed");
        return 1;
    }
    fill_pattern(small, total, 0);
    if (write_small(PATH_F, small, BIG) != 0) {
        report("tail", 0, "small base write failed");
        free(small);
        return 1;
    }
    /* Append a request that is not a multiple of a page nor a sector,
     * through the forced fallback. */
    uint8_t **fillers;
    uint8_t *tail = make_scattered(TAIL, &fillers);
    if (tail == MAP_FAILED) {
        report("tail", 0, "buffer construction failed");
        free(small);
        return 1;
    }
    fill_pattern(tail, TAIL, BIG);
    int fd = open(PATH_F, O_WRONLY | O_APPEND, 0600);
    if (fd < 0) {
        report("tail", 0, "append open failed");
        free(small);
        destroy_scattered(tail, TAIL, fillers);
        return 1;
    }
    ssize_t n = write(fd, tail, TAIL);
    close(fd);
    if (n != TAIL) {
        report("tail", 0, "tail write short");
        free(small);
        destroy_scattered(tail, TAIL, fillers);
        return 1;
    }
    /* Evict the block cache: the lwext4 bcache is ~16 blocks (64 KiB), so
     * a dummy file written after the tail flushes every cached block
     * (including the just-written tail, through the fallback) and drops
     * the clean ones. Without this, the verify would hit the cache and
     * never see the device sectors. */
    static uint8_t dummy[PAGE];
    memset(dummy, 0x5A, sizeof(dummy));
    int dfd = open("/work/dma-fallback-evict.bin", O_WRONLY | O_CREAT | O_TRUNC, 0600);
    if (dfd < 0) {
        report("tail", 0, "evict open failed");
        free(small);
        destroy_scattered(tail, TAIL, fillers);
        return 1;
    }
    for (int i = 0; i < 512; i++) /* 2 MiB >> 64 KiB cache */
        if (write(dfd, dummy, sizeof(dummy)) != (ssize_t)sizeof(dummy)) {
            report("tail", 0, "evict write failed");
            close(dfd);
            free(small);
            destroy_scattered(tail, TAIL, fillers);
            return 1;
        }
    close(dfd);
    unlink("/work/dma-fallback-evict.bin");
    long first = verify_file_small(PATH_F, total, 0);
    int ok = (first == (long)total);
    snprintf(d, sizeof(d), "first_bad_sector=%ld tail100=%d", first < 0 ? -1 : first / SECTOR,
             (int)(first >= (long)total ? 1 : 0));
    report("tail", ok, d);
    free(small);
    destroy_scattered(tail, TAIL, fillers);
    return ok ? 0 : 1;
}

static int test_guards(uint8_t **fillers, int npages)
{
    char d[160];
    int bad = 0;
    size_t first = 0;
    for (int i = 0; i < npages * FILLER_PER_PAGE; i++) {
        if (!fillers[i])
            continue;
        uint8_t *p = fillers[i];
        for (size_t j = 0; j < PAGE; j++) {
            if (p[j] != 0xCD) {
                if (!bad)
                    first = (size_t)i * PAGE + j;
                bad++;
            }
        }
    }
    snprintf(d, sizeof(d), "bad_bytes=%d first=%zu", bad, first);
    report("guards", bad == 0, d);
    return bad == 0 ? 0 : 1;
}

/* Build a scattered buffer whose filler frames carry a guard pattern; the
 * big read/write must leave every filler byte intact. */
static uint8_t *make_guarded_scattered(size_t len, uint8_t ***fillers)
{
    uint8_t *base = make_scattered(len, fillers);
    if (base == MAP_FAILED)
        return MAP_FAILED;
    /* ceil(len / PAGE): a non-page-aligned len (TAIL = 5220) spans two
     * pages; both must be made RW, or the second stays PROT_NONE and the
     * test SIGSEGVs on its own buffer (run36zk). */
    int npages = (int)((len + PAGE - 1) / PAGE);
    for (int i = 0; i < npages * FILLER_PER_PAGE; i++)
        if ((*fillers)[i])
            memset((*fillers)[i], 0xCD, PAGE);
    return base;
}

static int test_guard_round(void)
{
    uint8_t **fillers;
    uint8_t *wb = make_guarded_scattered(BIG, &fillers);
    if (wb == MAP_FAILED) {
        report("guards", 0, "buffer construction failed");
        return 1;
    }
    fill_pattern(wb, BIG, 0);
    int fd = open(PATH_F, O_WRONLY | O_CREAT | O_TRUNC, 0600);
    if (fd < 0) {
        report("guards", 0, "open failed");
        return 1;
    }
    ssize_t n = write(fd, wb, BIG);
    close(fd);
    int rc = 1;
    if (n == BIG) {
        uint8_t *rb = malloc(BIG);
        if (rb) {
            fd = open(PATH_F, O_RDONLY);
            if (fd >= 0) {
                n = read(fd, rb, BIG);
                close(fd);
                if (n == BIG && first_bad(rb, BIG, 0) == BIG)
                    rc = test_guards(fillers, (int)(BIG / PAGE));
                else
                    report("guards", 0, "read-back data mismatch");
                free(rb);
            } else {
                report("guards", 0, "reopen failed");
            }
        } else {
            report("guards", 0, "read buffer alloc failed");
        }
    } else {
        report("guards", 0, "big write short");
    }
    destroy_scattered(wb, BIG, fillers);
    return rc;
}

int main(void)
{
    printf("DMAFB begin free=%zu\n", free_bytes());
    if (fragment_allocator() != 0) {
        report("fragment", 0, "could not fragment the frame allocator");
        printf("DMAFB status=%s failures=%d\n", failures ? "FAIL" : "OK", failures);
        return 1;
    }
    test_write_fallback();
    test_read_fallback();
    test_tail();
    test_guard_round();
    printf("DMAFB status=%s failures=%d\n", failures ? "FAIL" : "OK", failures);
    return failures ? 1 : 0;
}
