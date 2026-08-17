// write-bounce-repro.c — C15 write-bounce regression.
//
// The frozen shape (focused timed-build) deadlocks because lwext4's
// file_write copies FROM the caller buffer while EXT4_GLOBAL is held; a
// non-resident FILE-BACKED user page faults into user_cow_int, whose
// file-backed resolution re-enters readat -> EXT4_GLOBAL.lock() on the
// SAME hart.  This repro makes that exact chain deterministic and minimal:
// mmap an ext4 file (MAP_PRIVATE, never touched), then write/writev/pwrite
// FROM that mapping into another ext4 file.
//
// RED (old kernel): the first write freezes the whole system (the runner
// times out; no group END).  GREEN (bounce kernel): all three writes
// complete, the destination hashes match the source, and the marker
// "WB status=OK failures=0" is printed.
//
// The writev leg intentionally requests 512 KiB (> the 64-page bounce cap):
// the kernel returns a POSIX-legal partial count and the test loops like a
// real write_all implementation, then verifies the content hash.

#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/uio.h>
#include <unistd.h>

#define SIZE (512 * 1024) /* 128 pages: > the 64-page bounce cap */
#define CHUNK (64 * 1024)

static int fail_count = 0;
#define CHECK(cond, msg)                                                       \
    do {                                                                       \
        if (cond) {                                                            \
            printf("WB test=%s status=OK detail=%s\n", g_test, msg);           \
        } else {                                                               \
            printf("WB test=%s status=FAIL detail=%s\n", g_test, msg);         \
            fail_count++;                                                      \
        }                                                                      \
    } while (0)

static const char *g_test = "bounce";

static uint64_t fnv1a(const uint8_t *p, size_t n) {
    uint64_t h = 0xcbf29ce484222325ULL;
    for (size_t i = 0; i < n; i++) {
        h ^= p[i];
        h *= 0x100000001b3ULL;
    }
    return h;
}

/* Fill heap buf with the deterministic pattern. */
static void fill(uint8_t *buf, size_t n) {
    for (size_t i = 0; i < n; i++)
        buf[i] = (uint8_t)(i * 131 + (i >> 8) * 7);
}

/* write_all-style loop: retries partial writes until done or error. */
static ssize_t write_loop(int fd, const void *buf, size_t n) {
    const uint8_t *p = buf;
    size_t done = 0;
    while (done < n) {
        ssize_t w = write(fd, p + done, n - done);
        if (w < 0)
            return -1;
        if (w == 0)
            return (ssize_t)done;
        done += (size_t)w;
    }
    return (ssize_t)done;
}

/* writev_all-style loop over the full iovec list. */
static ssize_t writev_loop(int fd, struct iovec *iov, int cnt) {
    ssize_t total = 0;
    while (1) {
        ssize_t w = writev(fd, iov, cnt);
        if (w < 0)
            return -1;
        if (w == 0)
            return total;
        total += w;
        /* consume the written prefix */
        size_t rem = (size_t)w;
        while (rem > 0 && cnt > 0) {
            if ((size_t)iov[0].iov_len <= rem) {
                rem -= (size_t)iov[0].iov_len;
                iov++;
                cnt--;
            } else {
                iov[0].iov_base = (uint8_t *)iov[0].iov_base + rem;
                iov[0].iov_len -= rem;
                rem = 0;
            }
        }
        if (cnt == 0)
            return total;
    }
}

/* read the whole file into heap, return FNV-1a */
static uint64_t file_hash(const char *path) {
    int fd = open(path, O_RDONLY);
    if (fd < 0)
        return 0;
    uint8_t *buf = malloc(SIZE);
    if (!buf) {
        close(fd);
        return 0;
    }
    size_t got = 0;
    while (got < SIZE) {
        ssize_t r = read(fd, buf + got, SIZE - got);
        if (r <= 0)
            break;
        got += (size_t)r;
    }
    close(fd);
    uint64_t h = fnv1a(buf, got);
    free(buf);
    return h;
}

int main(void) {
    /* The group stdout is a pipe: musl full-buffers stdio, so progress
     * prints would be lost when the old kernel freezes mid-run. */
    setvbuf(stdout, NULL, _IONBF, 0);
    printf("WB stage=start size=%d\n", SIZE);

    /* 1) create the source file with the pattern (heap buffer; anon
     * pages — the fault path never touches EXT4_GLOBAL, so this write is
     * safe even on the buggy kernel). */
    uint8_t *src = malloc(SIZE);
    if (!src) {
        printf("WB status=FAIL detail=malloc-src\n");
        return 1;
    }
    fill(src, SIZE);
    int fd = open("/glibc/wb-src.dat", O_CREAT | O_TRUNC | O_WRONLY, 0644);
    if (fd < 0) {
        printf("WB status=FAIL detail=open-src errno=%d\n", errno);
        return 1;
    }
    for (size_t off = 0; off < SIZE; off += CHUNK) {
        if (write_loop(fd, src + off, CHUNK) != (ssize_t)CHUNK) {
            printf("WB status=FAIL detail=write-src errno=%d\n", errno);
            return 1;
        }
    }
    close(fd);
    const uint64_t want_hash = fnv1a(src, SIZE);

    /* 2) mmap the source file; NEVER touch it before the write legs. */
    fd = open("/glibc/wb-src.dat", O_RDONLY);
    if (fd < 0) {
        printf("WB status=FAIL detail=open-src-mmap errno=%d\n", errno);
        return 1;
    }
    uint8_t *map = mmap(NULL, SIZE, PROT_READ, MAP_PRIVATE, fd, 0);
    close(fd);
    if (map == MAP_FAILED) {
        printf("WB status=FAIL detail=mmap errno=%d\n", errno);
        return 1;
    }
    printf("WB stage=mmapped addr=%p\n", (void *)map);

    /* 3) write() FROM the file-backed mapping (the old-kernel freeze). */
    printf("WB stage=write-begin\n");
    int out = open("/glibc/wb-dst-w.dat", O_CREAT | O_TRUNC | O_WRONLY, 0644);
    if (out < 0) {
        printf("WB status=FAIL detail=open-dst-w errno=%d\n", errno);
        return 1;
    }
    ssize_t w = write_loop(out, map, SIZE);
    close(out);
    CHECK(w == (ssize_t)SIZE, "write() full count");
    printf("WB stage=write-done n=%ld\n", (long)w);

    /* 4) writev() FROM the mapping; the kernel may return a partial count
     * (>64-page cap), the loop finishes it. */
    printf("WB stage=writev-begin\n");
    uint8_t *half1 = map + 0;
    uint8_t *half2 = map + SIZE / 2;
    struct iovec iov[2] = {
        {half1, SIZE / 2},
        {half2, SIZE / 2},
    };
    out = open("/glibc/wb-dst-v.dat", O_CREAT | O_TRUNC | O_WRONLY, 0644);
    if (out < 0) {
        printf("WB status=FAIL detail=open-dst-v errno=%d\n", errno);
        return 1;
    }
    ssize_t v = writev_loop(out, iov, 2);
    close(out);
    CHECK(v == (ssize_t)SIZE, "writev() full count after partials");
    printf("WB stage=writev-done n=%ld\n", (long)v);

    /* 5) pwrite() FROM the mapping at offset 0. */
    printf("WB stage=pwrite-begin\n");
    out = open("/glibc/wb-dst-p.dat", O_CREAT | O_TRUNC | O_WRONLY, 0644);
    if (out < 0) {
        printf("WB status=FAIL detail=open-dst-p errno=%d\n", errno);
        return 1;
    }
    ssize_t p = 0;
    size_t done = 0;
    while (done < SIZE) {
        ssize_t r = pwrite(out, map + done, SIZE - done, (off_t)done);
        if (r < 0) {
            p = -1;
            break;
        }
        if (r == 0)
            break;
        done += (size_t)r;
        p += r;
    }
    close(out);
    CHECK(p == (ssize_t)SIZE, "pwrite() full count");
    printf("WB stage=pwrite-done n=%ld\n", (long)p);

    /* 6) content verification: every destination hash must equal the
     * source hash. */
    uint64_t hw = file_hash("/glibc/wb-dst-w.dat");
    uint64_t hv = file_hash("/glibc/wb-dst-v.dat");
    uint64_t hp = file_hash("/glibc/wb-dst-p.dat");
    printf("WB hash src=%016llx w=%016llx v=%016llx p=%016llx\n",
           (unsigned long long)want_hash, (unsigned long long)hw,
           (unsigned long long)hv, (unsigned long long)hp);
    CHECK(hw == want_hash, "write() content hash");
    CHECK(hv == want_hash, "writev() content hash");
    CHECK(hp == want_hash, "pwrite() content hash");

    if (fail_count == 0) {
        printf("WB status=OK failures=0\n");
    } else {
        printf("WB status=FAIL failures=%d\n", fail_count);
    }
    return fail_count ? 1 : 0;
}
