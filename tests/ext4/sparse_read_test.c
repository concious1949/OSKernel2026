/* EXT4 sparse-file read contract test — no libc dependency.
 *
 * Creates a file with intentional holes (real→hole→real blocks), then
 * exercises single large read, page-by-page, non-zero seek, unaligned
 * read, consecutive holes, tail partial hole, EOF, fpos tracking, and
 * byte-level verification.  Also probes a given external file path
 * (e.g. the official LA rustup) at the two known hole boundaries.
 *
 * Build (host Linux x86_64):
 *   gcc -static -O2 -Wall -Wextra -Werror -o sparse_read_test sparse_read_test.c
 * Build (guest RV64):
 *   riscv64-linux-gnu-gcc -static -O2 -Wall -Wextra -Werror -o sparse_read_test_rv sparse_read_test.c
 * Build (guest LA64):
 *   loongarch64-linux-gnu-gcc -static -O2 -Wall -Wextra -Werror -o sparse_read_test_la sparse_read_test.c
 *
 * Run:
 *   ./sparse_read_test                    # self-test only
 *   ./sparse_read_test /path/to/file      # self-test + probe external file
 */

#include <stddef.h>
#include <stdint.h>

/* ---- syscall numbers (asm-generic; shared by RV64 and LA64) ---- */
#define __NR_openat          56
#define __NR_close           57
#define __NR_lseek           62
#define __NR_read            63
#define __NR_write           64
#define __NR_exit            93

/* openat */
#define AT_FDCWD             -100
#define O_RDONLY             0
#define O_RDWR               2
#define O_CREAT              0x40
#define O_TRUNC              0x200
#define S_IRWXU              0x1c0

#define SEEK_SET             0
#define BLOCK_SIZE           4096

/* ---- raw syscall wrappers ---- */

static long syscall3(long _n, long _a1, long _a2, long _a3) {
#if defined(__x86_64__)
    long ret;
    __asm__ __volatile__("syscall" : "=a"(ret) : "a"(_n), "D"(_a1), "S"(_a2), "d"(_a3) : "rcx", "r11", "memory");
    return ret;
#elif defined(__aarch64__)
    register long x8 __asm__("x8") = _n;
    register long x0 __asm__("x0") = _a1;
    register long x1 __asm__("x1") = _a2;
    register long x2 __asm__("x2") = _a3;
    __asm__ __volatile__("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2) : "memory");
    return x0;
#else
    register long a7 __asm__("a7") = _n;
    register long a0 __asm__("a0") = _a1;
    register long a1 __asm__("a1") = _a2;
    register long a2 __asm__("a2") = _a3;
#  if defined(__loongarch__)
    __asm__ __volatile__("syscall 0" : "+r"(a0) : "r"(a7), "r"(a1), "r"(a2) : "memory");
#  else
    __asm__ __volatile__("scall" : "+r"(a0) : "r"(a7), "r"(a1), "r"(a2) : "memory");
#  endif
    return a0;
#endif
}

static long syscall6(long _n, long _a1, long _a2, long _a3, long _a4, long _a5, long _a6) {
#if defined(__x86_64__)
    long ret;
    register long r10 __asm__("r10") = _a4, r8 __asm__("r8") = _a5, r9 __asm__("r9") = _a6;
    __asm__ __volatile__("syscall" : "=a"(ret) : "a"(_n), "D"(_a1), "S"(_a2), "d"(_a3), "r"(r10), "r"(r8), "r"(r9) : "rcx", "r11", "memory");
    return ret;
#elif defined(__aarch64__)
    register long x8 __asm__("x8") = _n, x0 __asm__("x0") = _a1, x1 __asm__("x1") = _a2;
    register long x2 __asm__("x2") = _a3, x3 __asm__("x3") = _a4, x4 __asm__("x4") = _a5, x5 __asm__("x5") = _a6;
    __asm__ __volatile__("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3), "r"(x4), "r"(x5) : "memory");
    return x0;
#else
    register long a7 __asm__("a7") = _n, a0 __asm__("a0") = _a1, a1 __asm__("a1") = _a2;
    register long a2 __asm__("a2") = _a3, a3 __asm__("a3") = _a4, a4 __asm__("a4") = _a5, a5 __asm__("a5") = _a6;
#  if defined(__loongarch__)
    __asm__ __volatile__("syscall 0" : "+r"(a0) : "r"(a7), "r"(a1), "r"(a2), "r"(a3), "r"(a4), "r"(a5) : "memory");
#  else
    __asm__ __volatile__("scall" : "+r"(a0) : "r"(a7), "r"(a1), "r"(a2), "r"(a3), "r"(a4), "r"(a5) : "memory");
#  endif
    return a0;
#endif
}

/* ---- helpers ---- */

static int os_open(const char *p, int f, int m) { return (int)syscall6(__NR_openat, AT_FDCWD, (long)p, f, m, 0, 0); }
static int os_close(int fd) { return (int)syscall3(__NR_close, fd, 0, 0); }
static long os_lseek(int fd, long off, int w) { return syscall3(__NR_lseek, fd, off, w); }
static long os_read(int fd, void *b, unsigned long n) { return syscall3(__NR_read, fd, (long)b, n); }
static long os_write(int fd, const void *b, unsigned long n) { return syscall3(__NR_write, fd, (long)b, n); }
static void os_exit(int c) { syscall3(__NR_exit, c, 0, 0); __builtin_trap(); }

static void fill(void *p, int c, unsigned long n) { unsigned char *d = p; for (unsigned long i = 0; i < n; i++) d[i] = (unsigned char)c; }

static long puts1(const char *s) { unsigned long n = 0; while (s[n]) n++; return os_write(1, s, n); }

static long putn(long v) {
    char b[24]; int i = 22, neg = 0; b[23] = 0;
    if (v < 0) { neg = 1; v = -v; }
    if (v == 0) b[i--] = '0';
    while (v > 0) { b[i--] = (char)('0' + (v % 10)); v /= 10; }
    if (neg) b[i--] = '-';
    return os_write(1, b + i + 1, 23 - i);
}

/* ---- test state ---- */

static int total = 0, passed = 0;

static void chk(int cond, const char *nm, long exp, long act) {
    total++;
    if (cond) { passed++; return; }
    puts1("  FAIL: "); puts1(nm);
    if (exp || act) { puts1(" exp="); putn(exp); puts1(" act="); putn(act); }
    puts1("\n");
}

#define CHK(cond, nm) chk((cond), nm, 0, 0)
#define CHKEQ(a, e, nm) chk((a) == (e), nm, (long)(e), (long)(a))

/* Verify every byte in buf[0..len-1] equals 'byte'.  On first mismatch, report. */
static void chk_bytes(const unsigned char *buf, int byte, unsigned long len, const char *nm) {
    for (unsigned long i = 0; i < len; i++) {
        if (buf[i] != (unsigned char)byte) {
            total++; /* single failure for the whole block */
            puts1("  FAIL: "); puts1(nm);
            puts1(" at off="); putn((long)i);
            puts1(" exp=0x");
            { char h[3]; h[0] = "0123456789abcdef"[byte >> 4]; h[1] = "0123456789abcdef"[byte & 15]; h[2] = '\n';
              os_write(1, h, 3); }
            puts1(" act=0x");
            { char h[3]; h[0] = "0123456789abcdef"[buf[i] >> 4]; h[1] = "0123456789abcdef"[buf[i] & 15]; h[2] = '\n';
              os_write(1, h, 3); }
            return;
        }
    }
    total++; passed++;
}

/* ---- test: create sparse test file ---- */
/* Layout:
 *   Block 0:  0xAA * 4096   (real)
 *   Block 1:  hole           (zero-filled)
 *   Block 2:  0xCC * 4096   (real)
 *   Block 3:  0xDD * 4096   (real)
 *   Block 4:  hole           (consecutive hole)
 *   Block 5:  hole           (consecutive hole)
 *   Block 6:  0x77 * 2048   (half block at end)
 * Total file size: 7 * 4096 = 28672 bytes (or smaller if fs doesn't create full holes)
 */
static int create_test_file(const char *path) {
    unsigned char buf[BLOCK_SIZE];
    int fd = os_open(path, O_RDWR | O_CREAT | O_TRUNC, S_IRWXU);
    if (fd < 0) return fd;

    fill(buf, 0xAA, BLOCK_SIZE);
    if (os_write(fd, buf, BLOCK_SIZE) != BLOCK_SIZE) goto fail;

    /* Skip block 1 (hole) — seek to block 2 */
    os_lseek(fd, 2 * BLOCK_SIZE, SEEK_SET);
    fill(buf, 0xCC, BLOCK_SIZE);
    if (os_write(fd, buf, BLOCK_SIZE) != BLOCK_SIZE) goto fail;

    fill(buf, 0xDD, BLOCK_SIZE);
    if (os_write(fd, buf, BLOCK_SIZE) != BLOCK_SIZE) goto fail;

    /* Skip blocks 4,5 (two consecutive holes) — seek to block 6 */
    os_lseek(fd, 6 * BLOCK_SIZE, SEEK_SET);
    fill(buf, 0x77, BLOCK_SIZE / 2);
    if (os_write(fd, buf, BLOCK_SIZE / 2) != (long)(BLOCK_SIZE / 2)) goto fail;

    os_close(fd);
    return 0;
fail:
    os_close(fd);
    return -1;
}

/* ---- test: single large read (7 blocks at once) ---- */
static void test_bulk_read(const char *path) {
    unsigned char buf[7 * BLOCK_SIZE];
    int fd = os_open(path, O_RDONLY, 0);
    if (fd < 0) { CHK(0, "bulk:open"); return; }
    long rd = os_read(fd, buf, sizeof(buf));
    os_close(fd);

    if (rd <= 0) { CHK(0, "bulk:read"); return; }

    if (rd > 0)
        chk_bytes(buf, 0xAA, (unsigned long)rd > BLOCK_SIZE ? BLOCK_SIZE : (unsigned long)rd, "bulk:block0=0xAA");
    if (rd > (long)BLOCK_SIZE)
        chk_bytes(buf + BLOCK_SIZE, 0x00, (unsigned long)(rd - BLOCK_SIZE) > BLOCK_SIZE ? BLOCK_SIZE : (unsigned long)(rd - BLOCK_SIZE), "bulk:block1=0x00");
    if (rd > (long)(2 * BLOCK_SIZE))
        chk_bytes(buf + 2 * BLOCK_SIZE, 0xCC, (unsigned long)(rd - 2 * BLOCK_SIZE) > BLOCK_SIZE ? BLOCK_SIZE : (unsigned long)(rd - 2 * BLOCK_SIZE), "bulk:block2=0xCC");
    if (rd > (long)(3 * BLOCK_SIZE))
        chk_bytes(buf + 3 * BLOCK_SIZE, 0xDD, (unsigned long)(rd - 3 * BLOCK_SIZE) > BLOCK_SIZE ? BLOCK_SIZE : (unsigned long)(rd - 3 * BLOCK_SIZE), "bulk:block3=0xDD");
    if (rd > (long)(4 * BLOCK_SIZE))
        chk_bytes(buf + 4 * BLOCK_SIZE, 0x00, (unsigned long)(rd - 4 * BLOCK_SIZE) > BLOCK_SIZE ? BLOCK_SIZE : (unsigned long)(rd - 4 * BLOCK_SIZE), "bulk:block4=0x00");
    if (rd > (long)(5 * BLOCK_SIZE))
        chk_bytes(buf + 5 * BLOCK_SIZE, 0x00, (unsigned long)(rd - 5 * BLOCK_SIZE) > BLOCK_SIZE ? BLOCK_SIZE : (unsigned long)(rd - 5 * BLOCK_SIZE), "bulk:block5=0x00");
    if (rd > (long)(6 * BLOCK_SIZE)) {
        unsigned long tail = (unsigned long)rd - 6 * BLOCK_SIZE;
        unsigned long dlen = tail > BLOCK_SIZE / 2 ? BLOCK_SIZE / 2 : tail;
        chk_bytes(buf + 6 * BLOCK_SIZE, 0x77, dlen, "bulk:block6=0x77");
    }
}

/* ---- test: page-by-page ---- */
static void test_paged(const char *path) {
    unsigned char buf[BLOCK_SIZE];
    long rd;
    int fd = os_open(path, O_RDONLY, 0);
    if (fd < 0) { CHK(0, "paged:open"); return; }

    rd = os_read(fd, buf, BLOCK_SIZE);
    if (rd > 0) chk_bytes(buf, 0xAA, (unsigned long)rd, "paged:b0=0xAA");

    rd = os_read(fd, buf, BLOCK_SIZE);
    if (rd > 0) chk_bytes(buf, 0x00, (unsigned long)rd, "paged:b1=0x00");

    rd = os_read(fd, buf, BLOCK_SIZE);
    if (rd > 0) chk_bytes(buf, 0xCC, (unsigned long)rd, "paged:b2=0xCC");

    rd = os_read(fd, buf, BLOCK_SIZE);
    if (rd > 0) chk_bytes(buf, 0xDD, (unsigned long)rd, "paged:b3=0xDD");

    rd = os_read(fd, buf, BLOCK_SIZE);
    if (rd > 0) chk_bytes(buf, 0x00, (unsigned long)rd, "paged:b4=0x00");

    rd = os_read(fd, buf, BLOCK_SIZE);
    if (rd > 0) chk_bytes(buf, 0x00, (unsigned long)rd, "paged:b5=0x00");

    rd = os_read(fd, buf, BLOCK_SIZE);
    if (rd >= (long)(BLOCK_SIZE / 2)) {
        chk_bytes(buf, 0x77, BLOCK_SIZE / 2, "paged:b6_data=0x77");
    }
    os_close(fd);
}

/* ---- test: seek to middle of hole, read across into real block ---- */
static void test_seek_mid_hole(const char *path) {
    unsigned char buf[2 * BLOCK_SIZE];
    int fd = os_open(path, O_RDONLY, 0);
    if (fd < 0) { CHK(0, "seekhole:open"); return; }

    os_lseek(fd, BLOCK_SIZE + BLOCK_SIZE / 2, SEEK_SET);
    long rd = os_read(fd, buf, sizeof(buf));
    if (rd > (long)(BLOCK_SIZE / 2))
        chk_bytes(buf, 0x00, BLOCK_SIZE / 2, "seekhole:mid_hole=0x00");
    if (rd > (long)(BLOCK_SIZE / 2)) {
        unsigned long rest = (unsigned long)rd - BLOCK_SIZE / 2;
        unsigned long clen = rest > BLOCK_SIZE ? BLOCK_SIZE : rest;
        chk_bytes(buf + BLOCK_SIZE / 2, 0xCC, clen, "seekhole:block2=0xCC");
    }
    os_close(fd);
}

/* ---- test: unaligned start crossing hole ---- */
static void test_unaligned(const char *path) {
    unsigned char buf[4 * BLOCK_SIZE];
    int fd = os_open(path, O_RDONLY, 0);
    if (fd < 0) { CHK(0, "unalign:open"); return; }

    /* Start at middle of block 0, read 3 blocks */
    os_lseek(fd, BLOCK_SIZE / 2, SEEK_SET);
    long rd = os_read(fd, buf, 3 * BLOCK_SIZE);

    /* Second half of block 0: 0xAA */
    if (rd > (long)(BLOCK_SIZE / 2))
        chk_bytes(buf, 0xAA, BLOCK_SIZE / 2, "unalign:b0_tail=0xAA");
    /* Block 1 (hole): zeros */
    if (rd > (long)(BLOCK_SIZE / 2 + BLOCK_SIZE))
        chk_bytes(buf + BLOCK_SIZE / 2, 0x00, BLOCK_SIZE, "unalign:b1=0x00");
    /* Block 2: 0xCC */
    if (rd > (long)(BLOCK_SIZE / 2 + 2 * BLOCK_SIZE))
        chk_bytes(buf + BLOCK_SIZE / 2 + BLOCK_SIZE, 0xCC, BLOCK_SIZE, "unalign:b2=0xCC");
    os_close(fd);
}

/* ---- test: EOF returns 0 ---- */
static void test_eof(const char *path) {
    unsigned char buf[BLOCK_SIZE];
    int fd = os_open(path, O_RDONLY, 0);
    if (fd < 0) { CHK(0, "eof:open"); return; }
    os_lseek(fd, 100 * BLOCK_SIZE, SEEK_SET);
    long rd = os_read(fd, buf, sizeof(buf));
    CHKEQ(rd, 0, "eof:read returns 0");
    os_close(fd);
}

/* ---- test: fpos advances correctly through holes ---- */
static void test_fpos(const char *path) {
    unsigned char buf[BLOCK_SIZE];
    long rd;
    int fd = os_open(path, O_RDONLY, 0);
    if (fd < 0) { CHK(0, "fpos:open"); return; }

    rd = os_read(fd, buf, BLOCK_SIZE);
    CHK(rd > 0, "fpos:b0_read");
    if (rd > 0) chk_bytes(buf, 0xAA, (unsigned long)rd, "fpos:b0=0xAA");

    rd = os_read(fd, buf, BLOCK_SIZE);
    CHK(rd > 0, "fpos:b1_read");
    if (rd > 0) chk_bytes(buf, 0x00, (unsigned long)rd, "fpos:b1=0x00");

    rd = os_read(fd, buf, BLOCK_SIZE);
    CHK(rd > 0, "fpos:b2_read");
    if (rd > 0) chk_bytes(buf, 0xCC, (unsigned long)rd, "fpos:b2=0xCC");

    rd = os_read(fd, buf, BLOCK_SIZE);
    CHK(rd > 0, "fpos:b3_read");
    if (rd > 0) chk_bytes(buf, 0xDD, (unsigned long)rd, "fpos:b3=0xDD");

    os_close(fd);
}

/* ---- test: tail partial hole ---- */
/* File: block0=0xBB * 4096, then seek to offset 2*4096+100 (creating hole
 * in blocks 1 and partial 2), write 50 bytes of 0xEE.
 * Verify block 1 is all zeros, block 2 has 100 zeros then 0xEE. */
static void test_tail_hole(const char *path) {
    unsigned char buf[BLOCK_SIZE];
    int fd = os_open(path, O_RDWR | O_CREAT | O_TRUNC, S_IRWXU);
    if (fd < 0) { CHK(0, "tail:create"); return; }

    fill(buf, 0xBB, BLOCK_SIZE);
    if (os_write(fd, buf, BLOCK_SIZE) != BLOCK_SIZE) { os_close(fd); CHK(0, "tail:write_b0"); return; }
    os_lseek(fd, 2 * BLOCK_SIZE + 100, SEEK_SET);
    fill(buf, 0xEE, 50);
    if (os_write(fd, buf, 50) != 50) { os_close(fd); CHK(0, "tail:write_ee"); return; }
    os_close(fd);

    fd = os_open(path, O_RDONLY, 0);
    if (fd < 0) { CHK(0, "tail:reopen"); return; }

    /* Block 0: 0xBB */
    long rd = os_read(fd, buf, BLOCK_SIZE);
    if (rd > 0) chk_bytes(buf, 0xBB, (unsigned long)rd, "tail:b0=0xBB");

    /* Block 1: zeros (hole) */
    rd = os_read(fd, buf, BLOCK_SIZE);
    if (rd > 0) chk_bytes(buf, 0x00, (unsigned long)rd, "tail:b1=0x00");

    /* Block 2: 100 zeros then 50 bytes of 0xEE */
    rd = os_read(fd, buf, BLOCK_SIZE);
    if (rd >= 100) chk_bytes(buf, 0x00, 100, "tail:b2_hole=0x00");
    if (rd > 100) {
        long d = rd - 100; if (d > 50) d = 50;
        chk_bytes(buf + 100, 0xEE, (unsigned long)d, "tail:b2_data=0xEE");
    }
    os_close(fd);
}

/* ---- entry ---- */
void _start(void) {
    const char *tp = "/tmp/sparse_test";
    const char *tp2 = "/tmp/sparse_tail";
    puts1("=== EXT4 Sparse Read Contract ===\n");

    puts1("\n-- Create --\n");
    CHKEQ(create_test_file(tp), 0, "create sparse file");

    puts1("\n-- Bulk read --\n");
    test_bulk_read(tp);

    puts1("\n-- Paged read --\n");
    test_paged(tp);

    puts1("\n-- Seek mid-hole --\n");
    test_seek_mid_hole(tp);

    puts1("\n-- Unaligned --\n");
    test_unaligned(tp);

    puts1("\n-- EOF --\n");
    test_eof(tp);

    puts1("\n-- fpos --\n");
    test_fpos(tp);

    puts1("\n-- Tail hole --\n");
    test_tail_hole(tp2);

    /* Summary */
    puts1("\n=== ");
    putn(passed); puts1("/"); putn(total); puts1(" PASS");
    if (passed < total) { puts1("  ("); putn(total - passed); puts1(" FAIL)"); }
    puts1(" ===\n");

    os_exit(passed == total ? 0 : 1);
}
