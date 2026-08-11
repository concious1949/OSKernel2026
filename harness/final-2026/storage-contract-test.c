/* C11 storage-contract regression test (dual-arch, static musl).
 *
 * Covers the POSIX semantics the kernel previously violated:
 *   A. ftruncate extension grows the file and zeroes the old-EOF tail.
 *   B. ftruncate shrink -> append -> re-extend keeps data.
 *   C. ftruncate gap reads as zeros (sparse hole).
 *   D. pwrite past EOF: data at the requested offset, gap zero-filled,
 *      shared file offset untouched; negative/overflow offsets error.
 *   E. lseek past EOF is legal; negative results are EINVAL.
 *   F. non-page-aligned MAP_SHARED: msync makes data visible to a
 *      concurrent fd WITHOUT growing the file to a page boundary.
 *   G. msync range/flag validation (unaligned addr, MS_INVALIDATE, unknown
 *      bits -> EINVAL instead of fake success).
 *
 * Prints one line per case ("C11-SC <case> ok|FAIL <detail>") and
 * "STORAGE-CONTRACT-ALL-GREEN" on full success; exits 0 only then.
 * Deterministic RED on the pre-C11 kernel (ftruncate no-op, lseek clamp,
 * pwrite EOF clamp, msync fake success).
 */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <unistd.h>

static int fails = 0;

#define CHECK(cond, fmt, ...)                                                  \
    do {                                                                       \
        if (cond) {                                                            \
            printf("C11-SC %-22s ok\n", __func__);                             \
        } else {                                                               \
            printf("C11-SC %-22s FAIL " fmt "\n", __func__, ##__VA_ARGS__);    \
            fails++;                                                           \
        }                                                                      \
    } while (0)

static char path_buf[128];

static int open_scratch(void) {
    snprintf(path_buf, sizeof(path_buf), "/tmp/c11sc-%ld", (long)getpid());
    int fd = open(path_buf, O_RDWR | O_CREAT | O_TRUNC, 0600);
    if (fd < 0) {
        printf("C11-SC setup FAIL open %s: %s\n", path_buf, strerror(errno));
        fails++;
    }
    return fd;
}

static int read_all(int fd, off_t off, char *buf, size_t len) {
    size_t got = 0;
    while (got < len) {
        ssize_t r = pread(fd, buf + got, len - got, off + got);
        if (r <= 0)
            break;
        got += (size_t)r;
    }
    return (int)got;
}

static int all_zero(const char *buf, size_t len) {
    for (size_t i = 0; i < len; i++)
        if (buf[i] != 0)
            return 0;
    return 1;
}

static int check_bytes(const char *buf, size_t len, char fill) {
    for (size_t i = 0; i < len; i++)
        if (buf[i] != fill)
            return 0;
    return 1;
}

/* A. ftruncate extension + old-EOF tail zeroing */
static void test_ftruncate_extend(void) {
    int fd = open_scratch();
    if (fd < 0)
        return;
    char data[3000];
    memset(data, 'A', sizeof(data));
    if (write(fd, data, sizeof(data)) != (ssize_t)sizeof(data)) {
        printf("C11-SC %-22s FAIL write: %s\n", __func__, strerror(errno));
        fails++;
        close(fd);
        unlink(path_buf);
        return;
    }
    if (ftruncate(fd, 8192) != 0) {
        CHECK(0, "ftruncate: %s", strerror(errno));
        close(fd);
        unlink(path_buf);
        return;
    }
    struct stat st;
    fstat(fd, &st);
    if (st.st_size != 8192) {
        CHECK(0, "size=%ld want 8192", (long)st.st_size);
        close(fd);
        unlink(path_buf);
        return;
    }
    char buf[8192 - 3000];
    int n = read_all(fd, 3000, buf, sizeof(buf));
    CHECK(n == (int)sizeof(buf) && all_zero(buf, sizeof(buf)),
          "tail n=%d zeros=%d", n, all_zero(buf, sizeof(buf)));
    close(fd);
    unlink(path_buf);
}

/* B. shrink -> append -> re-extend */
static void test_truncate_shrink_regrow(void) {
    int fd = open_scratch();
    if (fd < 0)
        return;
    char data[4096];
    memset(data, 'B', sizeof(data));
    write(fd, data, sizeof(data));
    if (ftruncate(fd, 2048) != 0 || ftruncate(fd, 4096) != 0) {
        /* shrink-then-grow must both succeed */
        CHECK(0, "ftruncate errno=%d", errno);
        close(fd);
        unlink(path_buf);
        return;
    }
    char head[2048];
    int n = read_all(fd, 0, head, sizeof(head));
    CHECK(n == 2048 && check_bytes(head, 2048, 'B'), "head n=%d", n);
    /* The re-extended region [2048,4096) must read zero. */
    char tail[2048];
    n = read_all(fd, 2048, tail, sizeof(tail));
    CHECK(n == 2048 && all_zero(tail, 2048), "tail n=%d zeros=%d", n, all_zero(tail, 2048));
    close(fd);
    unlink(path_buf);
}

/* C. gap reads as zeros after ftruncate extension (sparse hole) */
static void test_zero_hole(void) {
    int fd = open_scratch();
    if (fd < 0)
        return;
    char data[1000];
    memset(data, 'C', sizeof(data));
    write(fd, data, sizeof(data));
    if (ftruncate(fd, 10000) != 0) {
        CHECK(0, "ftruncate errno=%d", errno);
        close(fd);
        unlink(path_buf);
        return;
    }
    char hole[8000];
    int n = read_all(fd, 1000, hole, sizeof(hole));
    CHECK(n == 8000 && all_zero(hole, 8000), "hole n=%d zeros=%d", n, all_zero(hole, 8000));
    close(fd);
    unlink(path_buf);
}

/* D. pwrite past EOF: target offset, zero gap, offset preserved, errors */
static void test_pwrite_past_eof(void) {
    int fd = open_scratch();
    if (fd < 0)
        return;
    char data[1000];
    memset(data, 'D', sizeof(data));
    write(fd, data, sizeof(data));
    if (lseek(fd, 10, SEEK_SET) != 10) {
        CHECK(0, "lseek");
        close(fd);
        unlink(path_buf);
        return;
    }
    char payload[100];
    memset(payload, 'P', sizeof(payload));
    ssize_t w = pwrite(fd, payload, sizeof(payload), 5000);
    if (w != (ssize_t)sizeof(payload)) {
        CHECK(0, "pwrite n=%zd errno=%d", w, errno);
        close(fd);
        unlink(path_buf);
        return;
    }
    struct stat st;
    fstat(fd, &st);
    CHECK(st.st_size == 5100, "size=%ld want 5100", (long)st.st_size);
    char gap[4000];
    int n = read_all(fd, 1000, gap, sizeof(gap));
    CHECK(n == 4000 && all_zero(gap, 4000), "gap n=%d zeros=%d", n, all_zero(gap, 4000));
    char payload2[100];
    n = read_all(fd, 5000, payload2, sizeof(payload2));
    CHECK(n == 100 && check_bytes(payload2, 100, 'P'), "payload n=%d", n);
    off_t cur = lseek(fd, 0, SEEK_CUR);
    CHECK(cur == 10, "shared offset=%ld want 10", (long)cur);

    errno = 0;
    w = pwrite(fd, payload, 1, (off_t)-1);
    CHECK(w < 0 && (errno == EINVAL || errno == EFBIG), "negative offset errno=%d", errno);
    errno = 0;
    w = pwrite(fd, payload, 100, (off_t)0x7FFFFFFFFFFFFFF0LL);
    CHECK(w < 0, "overflow offset errno=%d", errno);
    close(fd);
    unlink(path_buf);
}

/* E. lseek past EOF legal; negative results EINVAL */
static void test_lseek_past_eof(void) {
    int fd = open_scratch();
    if (fd < 0)
        return;
    char data[1000];
    memset(data, 'E', sizeof(data));
    write(fd, data, sizeof(data));
    off_t o = lseek(fd, 50000, SEEK_SET);
    CHECK(o == 50000, "SEEK_SET past EOF=%ld", (long)o);
    o = lseek(fd, 1, SEEK_END);
    CHECK(o == 1001, "SEEK_END=%ld want 1001", (long)o);
    /* negative-result checks must run from a low offset (the SEEK_END
     * above left the offset at 1001, where -1 is legal) */
    o = lseek(fd, 0, SEEK_SET);
    errno = 0;
    o = lseek(fd, -1, SEEK_CUR);
    CHECK(o == -1 && errno == EINVAL, "SEEK_CUR -1 errno=%d", errno);
    errno = 0;
    o = lseek(fd, -100, SEEK_SET);
    CHECK(o == -1 && errno == EINVAL, "SEEK_SET -100 errno=%d", errno);
    close(fd);
    unlink(path_buf);
}

/* F/G. MAP_SHARED non-page-aligned: msync writeback, no page growth,
 *       flag validation */
static void test_msync_shared(void) {
    int fd = open_scratch();
    if (fd < 0)
        return;
    char data[1000];
    memset(data, 'F', sizeof(data));
    if (write(fd, data, sizeof(data)) != (ssize_t)sizeof(data)) {
        CHECK(0, "write: %s", strerror(errno));
        close(fd);
        unlink(path_buf);
        return;
    }
    /* second fd opened BEFORE the mapping: msync visibility check */
    int fd2 = open(path_buf, O_RDONLY);
    if (fd2 < 0) {
        CHECK(0, "open2: %s", strerror(errno));
        close(fd);
        unlink(path_buf);
        return;
    }
    char *map = mmap(NULL, 4096, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
    if (map == MAP_FAILED) {
        CHECK(0, "mmap: %s", strerror(errno));
        close(fd2);
        close(fd);
        unlink(path_buf);
        return;
    }
    /* write through the mapping: last file byte + byte past EOF */
    map[999] = 'Z';
    map[1500] = 'Q';
    if (msync(map, 4096, MS_SYNC) != 0) {
        CHECK(0, "msync: %s", strerror(errno));
        munmap(map, 4096);
        close(fd2);
        close(fd);
        unlink(path_buf);
        return;
    }
    struct stat st;
    fstat(fd, &st);
    CHECK(st.st_size == 1000, "size=%ld want 1000 (no page growth)", (long)st.st_size);
    char check[1000];
    int n = read_all(fd2, 0, check, sizeof(check));
    CHECK(n == 1000 && check[999] == 'Z' && check_bytes(check, 999, 'F'),
          "fd2 sees data n=%d last=%c", n, n > 999 ? check[999] : '?');
    /* msync flag/range validation (no fake success) */
    errno = 0;
    CHECK(msync(map + 1, 4096, MS_SYNC) == -1 && errno == EINVAL,
          "unaligned msync errno=%d", errno);
    errno = 0;
    CHECK(msync(map, 4096, MS_INVALIDATE) == -1 && errno == EINVAL,
          "MS_INVALIDATE errno=%d", errno);
    errno = 0;
    CHECK(msync(map, 4096, 0x80000000u) == -1 && errno == EINVAL,
          "unknown flags errno=%d", errno);
    munmap(map, 4096);
    close(fd2);
    close(fd);
    unlink(path_buf);
}

int main(void) {
    test_ftruncate_extend();
    test_truncate_shrink_regrow();
    test_zero_hole();
    test_pwrite_past_eof();
    test_lseek_past_eof();
    test_msync_shared();
    if (fails == 0) {
        printf("STORAGE-CONTRACT-ALL-GREEN\n");
        return 0;
    }
    printf("STORAGE-CONTRACT-FAILURES %d\n", fails);
    return 1;
}
