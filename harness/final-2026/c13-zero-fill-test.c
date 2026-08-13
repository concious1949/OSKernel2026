/* C13 minimal post-CAgent zero-fill regression test (dual-arch, static musl).
 *
 * Exactly the three zero-content cases that went RED after the cagent group
 * in C12 runs (RV/LA, C12 cagent-first order):
 *   A. ftruncate extension zeroes the old-EOF tail.
 *   C. ftruncate gap reads as zeros (sparse hole).
 *   D. pwrite past EOF: gap zero-filled, payload intact.
 *
 * Case bodies are copied verbatim from storage-contract-test.c so the C12
 * RED evidence maps 1:1.  Prints "C13-ZF <case> ok|FAIL <detail>" and
 * "C13-ZERO-FILL-ALL-GREEN" / "C13-ZERO-FILL-FAILURES N".
 */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <unistd.h>

static int fails = 0;

#define CHECK(cond, fmt, ...)                                                  \
    do {                                                                       \
        if (cond) {                                                            \
            printf("C13-ZF %-22s ok\n", __func__);                             \
        } else {                                                               \
            printf("C13-ZF %-22s FAIL " fmt "\n", __func__, ##__VA_ARGS__);    \
            fails++;                                                           \
        }                                                                      \
    } while (0)

static char path_buf[128];

static int open_scratch(void) {
    snprintf(path_buf, sizeof(path_buf), "/tmp/c13zf-%ld", (long)getpid());
    int fd = open(path_buf, O_RDWR | O_CREAT | O_TRUNC, 0600);
    if (fd < 0) {
        printf("C13-ZF setup FAIL open %s: %s\n", path_buf, strerror(errno));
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
        printf("C13-ZF %-22s FAIL write: %s\n", __func__, strerror(errno));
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

int main(void) {
    test_ftruncate_extend();
    test_zero_hole();
    test_pwrite_past_eof();
    if (fails == 0) {
        printf("C13-ZERO-FILL-ALL-GREEN\n");
        return 0;
    }
    printf("C13-ZERO-FILL-FAILURES %d\n", fails);
    return 1;
}
