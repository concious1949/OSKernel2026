/*
 * C239 focused virtio-blk DMA contiguity contract test (guest side).
 *
 * Background: the virtio queue builds one DMA descriptor per buffer, so the
 * device transfers [paddr, paddr+len) as one contiguous range. A multi-page
 * user buffer whose physical frames are scattered makes DMA beyond the first
 * frame read/write unrelated physical memory (Candidate 238 root cause:
 * corrupted file writes, frame-smashing reads). C239 bounces non-contiguous
 * payloads through physically-contiguous DMA frames.
 *
 * The I/O buffer is built PHYSICALLY SCATTERED on purpose: its pages are
 * allocated one per iteration with three filler pages in between (the frame
 * allocator hands out free frames in order, so page i of the buffer lands on
 * a frame with filler frames directly after it). The buffer stays virtually
 * contiguous via MAP_FIXED. On the unpatched kernel, a multi-page DMA then
 * reads/writes the FILLER frames beyond the first page: writes corrupt the
 * file, reads leave the buffer stale and smash the fillers.
 *
 * Sub-tests (each prints DMAWS test=<name> status=OK/FAIL detail=...):
 *   1. big-write-big-read - one 256 KiB write with a deterministic per-byte
 *      pattern, then one 256 KiB read-back, verified byte-exact.
 *   2. read-known-content - file written with single-page (safe) writes,
 *      then read back with one big (multi-page) buffer and verified.
 *   3. cross-page-unaligned - a 100-byte slice beginning 4090 bytes into the
 *      file, read into an unaligned buffer (crosses two physical pages;
 *      exercises the address-aware span check).
 *   4. within-page-unaligned - a 100-byte slice at a page-interior offset
 *      with an unaligned buffer (single-frame direct path coverage).
 *   5. guards - every filler frame must be byte-intact after the big read
 *      (a multi-page read on the unpatched kernel smashes the fillers).
 *
 * Exit status 0 iff every sub-test passes; final line:
 * DMAWS status=OK failures=0 | DMAWS status=FAIL failures=N.
 */

#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

#define PATH_F "/work/dma-bounce-test.bin"
#define BIG  (256 * 1024)
#define PAGE 4096
#define NPAGES (BIG / PAGE)
#define FILLER_PER_PAGE 3

static int failures;

static void report(const char *name, int ok, const char *detail)
{
    if (!ok)
        failures++;
    printf("DMAWS test=%s status=%s detail=%s\n", name,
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

static size_t first_bad(const uint8_t *buf, size_t len, size_t base)
{
    for (size_t i = 0; i < len; i++)
        if (buf[i] != pat(base + i))
            return i;
    return len;
}

/* Build a virtually contiguous, PHYSICALLY SCATTERED buffer of `len` bytes.
 * Every buffer page is followed by FILLER_PER_PAGE filler frames that stay
 * alive until `destroy_scattered`; the fillers are exactly the frames a
 * multi-page DMA hits after the first page. Returns the buffer base and
 * stores the filler pointers (N = NPAGES * FILLER_PER_PAGE) in *fillers.
 */
static uint8_t *make_scattered(size_t len, uint8_t ***fillers)
{
    uint8_t *base = mmap(NULL, len, PROT_NONE,
                         MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (base == MAP_FAILED)
        return MAP_FAILED;
    int npages = (int)(len / PAGE);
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
    int npages = (int)(len / PAGE);
    for (int i = 0; i < npages * FILLER_PER_PAGE; i++)
        if (fillers[i])
            munmap(fillers[i], PAGE);
    free(fillers);
    munmap(base, len);
}

/* create a fresh pattern file using single-page (DMA-safe) writes */
static int make_file_small(const char *path, size_t len)
{
    int fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0600);
    if (fd < 0) {
        report("setup", 0, "open create failed");
        return -1;
    }
    static uint8_t page[PAGE];
    size_t off = 0;
    while (off < len) {
        size_t chunk = len - off < PAGE ? len - off : PAGE;
        fill_pattern(page, chunk, off);
        ssize_t n = write(fd, page, chunk);
        if (n != (ssize_t)chunk) {
            report("setup", 0, "small write failed");
            close(fd);
            return -1;
        }
        off += chunk;
    }
    close(fd);
    return 0;
}

static int test_big_write_big_read(void)
{
    char d[160];
    uint8_t **wb_f, **rb_f;
    uint8_t *wb = make_scattered(BIG, &wb_f);
    uint8_t *rb = make_scattered(BIG, &rb_f);
    if (wb == MAP_FAILED || rb == MAP_FAILED) {
        report("big-write-big-read", 0, "buffer construction failed");
        return 1;
    }
    fill_pattern(wb, BIG, 0);
    int fd = open(PATH_F, O_WRONLY | O_CREAT | O_TRUNC, 0600);
    if (fd < 0) {
        report("big-write-big-read", 0, "open failed");
        return 1;
    }
    ssize_t n = write(fd, wb, BIG);
    close(fd);
    if (n != BIG) {
        report("big-write-big-read", 0, "big write short");
        return 1;
    }
    fd = open(PATH_F, O_RDONLY);
    if (fd < 0) {
        report("big-write-big-read", 0, "reopen failed");
        return 1;
    }
    n = read(fd, rb, BIG);
    close(fd);
    if (n != BIG) {
        report("big-write-big-read", 0, "big read short");
        return 1;
    }
    size_t bad = first_bad(rb, BIG, 0);
    int ok = (bad == BIG);
    snprintf(d, sizeof(d), "first_bad=%zu page0=%d tail=%d", bad,
             (int)(rb[0] == pat(0)), (int)(rb[BIG - 1] == pat(BIG - 1)));
    report("big-write-big-read", ok, d);
    destroy_scattered(wb, BIG, wb_f);
    destroy_scattered(rb, BIG, rb_f);
    return ok ? 0 : 1;
}

static int test_read_known_content(void)
{
    char d[96];
    if (make_file_small(PATH_F, BIG) != 0)
        return 1;
    uint8_t **rb_f;
    uint8_t *rb = make_scattered(BIG, &rb_f);
    if (rb == MAP_FAILED) {
        report("read-known-content", 0, "buffer construction failed");
        return 1;
    }
    int fd = open(PATH_F, O_RDONLY);
    if (fd < 0) {
        report("read-known-content", 0, "open failed");
        return 1;
    }
    ssize_t n = read(fd, rb, BIG);
    close(fd);
    if (n != BIG) {
        report("read-known-content", 0, "read short");
        return 1;
    }
    size_t bad = first_bad(rb, BIG, 0);
    int ok = (bad == BIG);
    snprintf(d, sizeof(d), "first_bad=%zu page0=%d tail=%d", bad,
             (int)(rb[0] == pat(0)), (int)(rb[BIG - 1] == pat(BIG - 1)));
    report("read-known-content", ok, d);
    destroy_scattered(rb, BIG, rb_f);
    return ok ? 0 : 1;
}

static int test_slice(size_t file_off, size_t buf_off, size_t len,
                      const char *name)
{
    char d[128];
    if (make_file_small(PATH_F, BIG) != 0)
        return 1;
    size_t total = buf_off + len + 16;
    uint8_t *buf = mmap(NULL, total, PROT_READ | PROT_WRITE,
                        MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (buf == MAP_FAILED) {
        report(name, 0, "mmap failed");
        return 1;
    }
    memset(buf, 0xaa, total);
    int fd = open(PATH_F, O_RDONLY);
    if (fd < 0) {
        report(name, 0, "open failed");
        return 1;
    }
    ssize_t n = pread(fd, buf + buf_off, len, (off_t)file_off);
    close(fd);
    if (n != (ssize_t)len) {
        snprintf(d, sizeof(d), "pread short n=%zd errno=%d", n, errno);
        report(name, 0, d);
        return 1;
    }
    int ok = 1;
    for (size_t i = 0; i < len; i++)
        if (buf[buf_off + i] != pat(file_off + i))
            ok = 0;
    for (size_t i = 0; i < buf_off; i++)
        if (buf[i] != 0xaa)
            ok = 0;
    for (size_t i = buf_off + len; i < total; i++)
        if (buf[i] != 0xaa)
            ok = 0;
    snprintf(d, sizeof(d), "file_off=%zu buf_off=%zu len=%zu", file_off,
             buf_off, len);
    report(name, ok, d);
    munmap(buf, total);
    return ok ? 0 : 1;
}

static int test_guards(void)
{
    char d[96];
    const size_t RBUF = 128 * 1024;
    if (make_file_small(PATH_F, BIG) != 0)
        return 1;
    uint8_t **rb_f;
    uint8_t *rb = make_scattered(RBUF, &rb_f);
    if (rb == MAP_FAILED) {
        report("guards", 0, "buffer construction failed");
        return 1;
    }
    int fd = open(PATH_F, O_RDONLY);
    if (fd < 0) {
        report("guards", 0, "open failed");
        return 1;
    }
    ssize_t n = read(fd, rb, RBUF);
    close(fd);
    if (n != (ssize_t)RBUF) {
        report("guards", 0, "read short");
        return 1;
    }
    /* every filler frame must still be exactly the byte we wrote there */
    size_t damaged = 0;
    int npages = (int)(RBUF / PAGE);
    for (int i = 0; i < npages * FILLER_PER_PAGE; i++) {
        uint8_t *f = rb_f[i];
        for (int b = 0; b < PAGE; b++) {
            if (f[b] != 0) {
                damaged++;
                break;
            }
        }
    }
    int ok = (damaged == 0);
    snprintf(d, sizeof(d), "damaged_filler_frames=%zu", damaged);
    report("guards", ok, d);
    destroy_scattered(rb, RBUF, rb_f);
    return ok ? 0 : 1;
}

int main(void)
{
    printf("DMAWS begin pid=%d\n", getpid());
    fflush(stdout);
    test_big_write_big_read();
    test_read_known_content();
    test_slice(4090, 3, 100, "cross-page-unaligned");
    test_slice(2048, 3, 100, "within-page-unaligned");
    test_guards();
    if (failures == 0) {
        printf("DMAWS status=OK failures=0\n");
        fflush(stdout);
        return 0;
    }
    printf("DMAWS status=FAIL failures=%d\n", failures);
    fflush(stdout);
    return 1;
}
