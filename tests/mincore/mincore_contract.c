/* mincore raw syscall contract test — no libc dependency.
 *
 * Build (host Linux x86_64):
 *   gcc -static -O2 -Wall -Wextra -Werror -o mincore_contract mincore_contract.c
 * Build (guest RV64):
 *   riscv64-linux-gnu-gcc -static -O2 -Wall -Wextra -Werror -o mincore_contract_rv mincore_contract.c
 * Build (guest LA64):
 *   loongarch64-linux-gnu-gcc -static -O2 -Wall -Wextra -Werror -o mincore_contract_la mincore_contract.c
 *
 * Run:
 *   ./mincore_contract          # human-readable
 *   ./mincore_contract --json   # machine-readable
 */

#include <stddef.h>
#include <stdint.h>
#include <sys/types.h>

/* ---- syscall numbers ---- */
#if defined(__riscv)
#  define __NR_mincore 232
#  define __NR_mmap    222
#  define __NR_munmap  215
#elif defined(__loongarch64)
#  define __NR_mincore 232
#  define __NR_mmap    222
#  define __NR_munmap  215
#elif defined(__x86_64__)
#  define __NR_mincore 27
#  define __NR_mmap    9
#  define __NR_munmap  11
#elif defined(__aarch64__)
#  define __NR_mincore 232
#  define __NR_mmap    222
#  define __NR_munmap  215
#else
#  error "unsupported architecture"
#endif

/* ---- architecture-specific raw syscall ---- */
#if defined(__x86_64__)
static long syscall6(long n, long a1, long a2, long a3, long a4, long a5, long a6) {
    long ret;
    register long r10 __asm__("r10") = a4;
    register long r8  __asm__("r8")  = a5;
    register long r9  __asm__("r9")  = a6;
    __asm__ __volatile__(
        "syscall"
        : "=a"(ret)
        : "a"(n), "D"(a1), "S"(a2), "d"(a3), "r"(r10), "r"(r8), "r"(r9)
        : "rcx", "r11", "memory");
    return ret;
}
#elif defined(__aarch64__)
static long syscall6(long n, long a1, long a2, long a3, long a4, long a5, long a6) {
    register long x8 __asm__("x8") = n;
    register long x0 __asm__("x0") = a1;
    register long x1 __asm__("x1") = a2;
    register long x2 __asm__("x2") = a3;
    register long x3 __asm__("x3") = a4;
    register long x4 __asm__("x4") = a5;
    register long x5 __asm__("x5") = a6;
    __asm__ __volatile__("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3), "r"(x4), "r"(x5) : "memory");
    return x0;
}
#else
/* RISC-V and LoongArch both use the same calling convention with "scall" */
static long syscall6(long n, long a1, long a2, long a3, long a4, long a5, long a6) {
    register long a7 __asm__("a7") = n;
    register long a0 __asm__("a0") = a1;
    register long a1 __asm__("a1") = a2;
    register long a2 __asm__("a2") = a3;
    register long a3 __asm__("a3") = a4;
    register long a4 __asm__("a4") = a5;
    register long a5 __asm__("a5") = a6;
    __asm__ __volatile__("scall" : "+r"(a0) : "r"(a7), "r"(a1), "r"(a2), "r"(a3), "r"(a4), "r"(a5) : "memory");
    return a0;
}
#endif

static long syscall3(long n, long a1, long a2, long a3) {
    return syscall6(n, a1, a2, a3, 0, 0, 0);
}

static long raw_mincore(void *addr, size_t length, unsigned char *vec) {
    return syscall3(__NR_mincore, (long)addr, (long)length, (long)vec);
}

static void *raw_mmap(void *addr, size_t length, int prot, int flags, int fd, off_t offset) {
    long r = syscall6(__NR_mmap, (long)addr, (long)length, (long)prot,
                      (long)flags, (long)fd, (long)offset);
    if (r < 0 && r > -4096) return (void *)-1;
    return (void *)r;
}

static int raw_munmap(void *addr, size_t length) {
    long r = syscall6(__NR_munmap, (long)addr, (long)length, 0, 0, 0, 0);
    return (r == 0) ? 0 : -1;
}

/* ---- minimal libc replacements ---- */
static size_t _strlen(const char *s) {
    const char *p = s;
    while (*p) p++;
    return (size_t)(p - s);
}

static void _itoa(unsigned long v, char *out) {
    char tmp[32];
    int i = 0;
    if (v == 0) { out[0] = '0'; out[1] = '\0'; return; }
    while (v > 0) { tmp[i++] = (char)('0' + (v % 10)); v /= 10; }
    int j = 0;
    while (i > 0) out[j++] = tmp[--i];
    out[j] = '\0';
}

static void _itoa_signed(long v, char *out) {
    if (v < 0) { out[0] = '-'; _itoa((unsigned long)(-v), out + 1); }
    else _itoa((unsigned long)v, out);
}

struct _buf { char *p; char *end; };

static void _bputc(struct _buf *b, char c) { if (b->p < b->end) *b->p++ = c; }
static void _bputs(struct _buf *b, const char *s) { while (*s) _bputc(b, *s++); }
static void _bputu(struct _buf *b, unsigned long v) { char s[32]; _itoa(v, s); _bputs(b, s); }
static void _bputi(struct _buf *b, long v) { char s[32]; _itoa_signed(v, s); _bputs(b, s); }

static long _write_all(int fd, const void *buf, size_t len) {
    const char *p = (const char *)buf;
    size_t left = len;
    while (left > 0) {
        long r = syscall3(64 /* write */, (long)fd, (long)p, (long)left);
        if (r <= 0) return r;
        p += (size_t)r;
        left -= (size_t)r;
    }
    return (long)len;
}

static __attribute__((noreturn)) void _exit(int code) {
    syscall3(93 /* exit_group */, (long)code, 0, 0);
    for (;;) {}
}

/* ---- constants ---- */
#ifndef MAP_ANONYMOUS
#define MAP_ANONYMOUS 0x20
#endif
#ifndef MAP_PRIVATE
#define MAP_PRIVATE 0x02
#endif
#ifndef MAP_FIXED
#define MAP_FIXED 0x10
#endif
#ifndef MAP_POPULATE
#define MAP_POPULATE 0x008000
#endif
#ifndef PROT_READ
#define PROT_READ 0x1
#endif
#ifndef PROT_WRITE
#define PROT_WRITE 0x2
#endif

#define PAGE_SIZE 4096L
#define FOUR_GIB 0x100000000UL

/* ---- test infra ---- */
static int test_count = 0;
static int pass_count = 0;
static int fail_count = 0;
static int json_mode = 0;

static void test_start(const char *name) {
    test_count++;
    if (!json_mode) {
        char buf[8]; _itoa((unsigned long)test_count, buf);
        _write_all(1, "[", 1);
        _write_all(1, buf, _strlen(buf));
        _write_all(1, "] ", 2);
        _write_all(1, name, _strlen(name));
        _write_all(1, " ... ", 5);
    }
}

static void test_pass(void) {
    pass_count++;
    if (json_mode) return;
    _write_all(1, "PASS\n", 5);
}

static void test_fail(const char *reason) {
    fail_count++;
    if (json_mode) return;
    _write_all(1, "FAIL: ", 6);
    _write_all(1, reason, _strlen(reason));
    _write_all(1, "\n", 1);
}

static void test_result(const char *name, int ok, const char *reason) {
    test_start(name);
    if (ok) test_pass();
    else test_fail(reason ? reason : "unexpected result");
}

/* ---- json helpers ---- */
static int first_json = 1;
static char json_buf[2048];

static void json_header(void) {
    if (!json_mode) return;
    _write_all(1, "{\"results\":[", 12);
}

static void json_entry(const char *name, int ok, const char *detail, long rc) {
    if (!json_mode) return;
    struct _buf b = {json_buf, json_buf + sizeof(json_buf)};
    _bputc(&b, first_json ? ' ' : ',');
    first_json = 0;
    _bputs(&b, "{\"t\":\""); _bputs(&b, name);
    _bputs(&b, "\",\"p\":"); _bputc(&b, ok ? '1' : '0');
    if (detail) { _bputs(&b, ",\"d\":\""); _bputs(&b, detail); _bputc(&b, '"'); }
    _bputs(&b, ",\"rc\":"); _bputi(&b, rc);
    _bputc(&b, '}');
    *b.p = '\0';
    _write_all(1, json_buf, _strlen(json_buf));
}

static void json_footer(int total, int pass, int fail) {
    if (!json_mode) return;
    struct _buf b = {json_buf, json_buf + sizeof(json_buf)};
    _bputs(&b, "],\"total\":"); _bputu(&b, (unsigned long)total);
    _bputs(&b, ",\"pass\":"); _bputu(&b, (unsigned long)pass);
    _bputs(&b, ",\"fail\":"); _bputu(&b, (unsigned long)fail);
    _bputs(&b, "}\n");
    *b.p = '\0';
    _write_all(1, json_buf, _strlen(json_buf));
}

/* ---- mincore vec checker ---- */
static int check_vec(const unsigned char *vec, size_t pages, unsigned char expected) {
    size_t i;
    for (i = 0; i < pages; i++) {
        if ((vec[i] & 0x01) != (expected & 0x01)) {
            return 0;
        }
    }
    return 1;
}

/* ================================================================
 * T1: Mapped + touched pages -> resident (0x01)
 * ================================================================ */
static int test_mapped_resident(void) {
    size_t len = 4 * (size_t)PAGE_SIZE;
    unsigned char *p = (unsigned char *)raw_mmap(NULL, len, PROT_READ | PROT_WRITE,
        MAP_PRIVATE | MAP_ANONYMOUS | MAP_POPULATE, -1, 0);
    if (!p || p == (unsigned char *)-1) { test_result("mapped-resident", 0, "mmap failed"); return 1; }
    size_t i;
    for (i = 0; i < 4; i++) p[i * PAGE_SIZE] = (unsigned char)i;
    unsigned char vec[4];
    long rc = raw_mincore(p, len, vec);
    int ok = (rc == 0) && check_vec(vec, 4, 0x01);
    test_result("mapped-resident", ok, ok ? NULL : "mincore failed or not resident");
    json_entry("mapped-resident", ok, ok ? "all pages resident" : "FAIL", rc);
    raw_munmap(p, len);
    return ok ? 0 : 1;
}

/* T2: Unmapped range -> ENOMEM */
static int test_unmapped_range(void) {
    unsigned char *addr = (unsigned char *)(PAGE_SIZE * 256);
    unsigned char vec[16];
    long rc = raw_mincore(addr, (size_t)PAGE_SIZE * 4, vec);
    int ok = (rc != 0);
    test_result("unmapped-range", ok, ok ? "correctly rejected" : "FALSE RESIDENT (returned 0!)");
    json_entry("unmapped-range", ok, ok ? "ENOMEM/EINVAL" : "FALSE RESIDENT", rc);
    return ok ? 0 : 1;
}

/* T3: addr==0 -> EINVAL */
static int test_addr_null(void) {
    unsigned char vec[16];
    long rc = raw_mincore(NULL, (size_t)PAGE_SIZE, vec);
    int ok = (rc != 0);
    test_result("addr-null", ok, ok ? "rejected" : "accepted NULL (EINVAL expected)");
    json_entry("addr-null", ok, ok ? "EINVAL" : "accepted NULL", rc);
    return ok ? 0 : 1;
}

/* T4: length==0 -> EINVAL */
static int test_length_zero(void) {
    unsigned char *p = (unsigned char *)raw_mmap(NULL, (size_t)PAGE_SIZE, PROT_READ | PROT_WRITE,
        MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (!p || p == (unsigned char *)-1) { test_result("length-zero", 0, "mmap failed"); return 1; }
    unsigned char vec[16];
    long rc = raw_mincore(p, 0, vec);
    int ok = (rc != 0);
    test_result("length-zero", ok, ok ? "rejected" : "accepted len=0");
    json_entry("length-zero", ok, ok ? "EINVAL" : "accepted len=0", rc);
    raw_munmap(p, (size_t)PAGE_SIZE);
    return ok ? 0 : 1;
}

/* T5: Length overflow (addr+length wraps) -> ENOMEM/EINVAL */
static int test_length_overflow(void) {
    unsigned char *p = (unsigned char *)raw_mmap(NULL, (size_t)PAGE_SIZE, PROT_READ | PROT_WRITE,
        MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (!p || p == (unsigned char *)-1) { test_result("length-overflow", 0, "mmap failed"); return 1; }
    unsigned char vec[16];
    size_t huge = (size_t)(-(long)(unsigned long)p);
    long rc = raw_mincore(p, huge, vec);
    int ok = (rc != 0);
    test_result("length-overflow", ok, ok ? "rejected" : "accepted overflow (should reject)");
    json_entry("length-overflow", ok, ok ? "ENOMEM/EINVAL" : "accepted overflow", rc);
    raw_munmap(p, (size_t)PAGE_SIZE);
    return ok ? 0 : 1;
}

/* T6: Bad vec pointer -> EFAULT */
static int test_bad_vec(void) {
    unsigned char *p = (unsigned char *)raw_mmap(NULL, (size_t)PAGE_SIZE, PROT_READ | PROT_WRITE,
        MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (!p || p == (unsigned char *)-1) { test_result("bad-vec", 0, "mmap failed"); return 1; }
    p[0] = 1;
    long rc = raw_mincore(p, (size_t)PAGE_SIZE, (unsigned char *)-1);
    int ok = (rc != 0);
    test_result("bad-vec", ok, ok ? "rejected (EFAULT)" : "accepted bad ptr");
    json_entry("bad-vec", ok, ok ? "EFAULT" : "accepted bad ptr", rc);
    raw_munmap(p, (size_t)PAGE_SIZE);
    return ok ? 0 : 1;
}

/* T7: Unaligned address — Linux rounds down to page boundary */
static int test_unaligned_addr(void) {
    unsigned char *p = (unsigned char *)raw_mmap(NULL, (size_t)PAGE_SIZE * 2, PROT_READ | PROT_WRITE,
        MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (!p || p == (unsigned char *)-1) { test_result("unaligned-addr", 0, "mmap failed"); return 1; }
    p[0] = 1; p[PAGE_SIZE] = 2;
    unsigned char vec[4];
    long rc = raw_mincore(p + 1, (size_t)PAGE_SIZE, vec);
    int ok = (rc == 0) && check_vec(vec, 1, 0x01);
    test_result("unaligned-addr", ok, ok ? "works (rounds down)" : "rejected or wrong result");
    json_entry("unaligned-addr", ok, ok ? "resident" : "FAIL", rc);
    raw_munmap(p, (size_t)PAGE_SIZE * 2);
    return ok ? 0 : 1;
}

/* T8: Partially mapped range -> ENOMEM */
static int test_partial_range(void) {
    unsigned char *p = (unsigned char *)raw_mmap(NULL, (size_t)PAGE_SIZE * 2, PROT_READ | PROT_WRITE,
        MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (!p || p == (unsigned char *)-1) { test_result("partial-range", 0, "mmap failed"); return 1; }
    p[0] = 1;
    raw_munmap(p + PAGE_SIZE, (size_t)PAGE_SIZE);
    unsigned char vec[4];
    long rc = raw_mincore(p, (size_t)PAGE_SIZE * 2, vec);
    int ok = (rc != 0);
    test_result("partial-range", ok, ok ? "ENOMEM for unmapped page" : "returned 0 (wrong!)");
    json_entry("partial-range", ok, ok ? "ENOMEM" : "returned 0", rc);
    raw_munmap(p, (size_t)PAGE_SIZE);
    return ok ? 0 : 1;
}

/* T9: Read-only mapped page -> resident */
static int test_readonly_resident(void) {
    unsigned char *p = (unsigned char *)raw_mmap(NULL, (size_t)PAGE_SIZE, PROT_READ,
        MAP_PRIVATE | MAP_ANONYMOUS | MAP_POPULATE, -1, 0);
    if (!p || p == (unsigned char *)-1) { test_result("readonly-resident", 0, "mmap failed"); return 1; }
    unsigned char vec[2];
    long rc = raw_mincore(p, (size_t)PAGE_SIZE, vec);
    int ok = (rc == 0) && (vec[0] & 0x01);
    test_result("readonly-resident", ok, ok ? "resident" : "not resident");
    json_entry("readonly-resident", ok, ok ? "resident" : "FAIL", rc);
    raw_munmap(p, (size_t)PAGE_SIZE);
    return ok ? 0 : 1;
}

/* T10: Mixed residency — touched vs untouched pages */
static int test_mixed_residency(void) {
    unsigned char *p = (unsigned char *)raw_mmap(NULL, (size_t)PAGE_SIZE * 3, PROT_READ | PROT_WRITE,
        MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (!p || p == (unsigned char *)-1) { test_result("mixed-residency", 0, "mmap failed"); return 1; }
    p[0] = 'A';
    p[PAGE_SIZE * 2] = 'C';
    /* page 1 untouched — lazily-allocated kernels may flag it non-resident */
    unsigned char vec[3];
    long rc = raw_mincore(p, (size_t)PAGE_SIZE * 3, vec);
    int ok = (rc == 0) && (vec[0] & 0x01) && (vec[2] & 0x01);
    test_result("mixed-residency", ok, ok ? "touched pages resident" : "touched pages NOT resident");
    json_entry("mixed-residency", ok, ok ? "touched residential" : "FAIL", rc);
    raw_munmap(p, (size_t)PAGE_SIZE * 3);
    return ok ? 0 : 1;
}

/* T11: Above-4GiB mapping (on 64-bit architectures with large VA) */
static int test_above_4gib(void) {
    unsigned char *p = (unsigned char *)raw_mmap(NULL, (size_t)PAGE_SIZE * 4, PROT_READ | PROT_WRITE,
        MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (!p || p == (unsigned char *)-1) { test_result("above-4gib", 0, "mmap failed"); return 1; }
    if ((unsigned long)p < FOUR_GIB) {
        test_result("above-4gib", 0, "mapped below 4 GiB (VA-limited arch)");
        json_entry("above-4gib", 0, "below 4GiB", 0);
        raw_munmap(p, (size_t)PAGE_SIZE * 4);
        return 1;
    }
    p[0] = 0x42;
    unsigned char vec[2];
    long rc = raw_mincore(p, (size_t)PAGE_SIZE, vec);
    int ok = (rc == 0) && (vec[0] & 0x01);
    test_result("above-4gib", ok, ok ? "resident above 4 GiB" : "FAIL — rejected");
    json_entry("above-4gib", ok, ok ? "resident" : "FAIL", rc);
    raw_munmap(p, (size_t)PAGE_SIZE);
    return ok ? 0 : 1;
}

/* T12: Single page */
static int test_single_page(void) {
    unsigned char *p = (unsigned char *)raw_mmap(NULL, (size_t)PAGE_SIZE, PROT_READ | PROT_WRITE,
        MAP_PRIVATE | MAP_ANONYMOUS | MAP_POPULATE, -1, 0);
    if (!p || p == (unsigned char *)-1) { test_result("single-page", 0, "mmap failed"); return 1; }
    p[0] = 'X';
    unsigned char vec[2];
    long rc = raw_mincore(p, (size_t)PAGE_SIZE, vec);
    int ok = (rc == 0) && (vec[0] & 0x01);
    test_result("single-page", ok, ok ? "resident" : "FAIL");
    json_entry("single-page", ok, ok ? "resident" : "FAIL", rc);
    raw_munmap(p, (size_t)PAGE_SIZE);
    return ok ? 0 : 1;
}

int main(int argc, char **argv) {
    (void)argc;
    if (argv[1] && argv[1][0] == '-' && argv[1][1] == '-' && argv[1][2] == 'j') json_mode = 1;

    json_header();

    int fail = 0;
    fail |= test_mapped_resident();
    fail |= test_single_page();
    fail |= test_readonly_resident();
    fail |= test_unmapped_range();
    fail |= test_addr_null();
    fail |= test_length_zero();
    fail |= test_length_overflow();
    fail |= test_bad_vec();
    fail |= test_unaligned_addr();
    fail |= test_partial_range();
    fail |= test_mixed_residency();
    fail |= test_above_4gib();

    json_footer(test_count, pass_count, fail_count);

    if (!json_mode) {
        char buf[64];
        struct _buf b = {buf, buf + sizeof(buf)};
        _bputs(&b, "\n");
        _bputu(&b, (unsigned long)pass_count); _bputs(&b, " PASS, ");
        _bputu(&b, (unsigned long)fail_count); _bputs(&b, " FAIL (");
        _bputu(&b, (unsigned long)test_count); _bputs(&b, " total)\n");
        *b.p = '\0';
        _write_all(1, buf, _strlen(buf));
    }

    _exit(fail > 0 ? 1 : 0);
}
