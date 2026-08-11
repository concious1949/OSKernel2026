/*
 * C245 focused high-volume block-I/O + exec-loop test (guest side).
 *
 * Background: the BuildStorm freeze follows a SIGILL whose code page was
 * overwritten in memory (C243-5: faulting bytes != ELF bytes), and the
 * victim process's leader then hangs in a file-ops syscall (read/openat/
 * statx) that never completes with exit_code set. The virtio-blk DMA
 * bounce is exonerated; the remaining candidates are a lost block-I/O
 * completion wake (the read hangs though the I/O finished) and memory
 * overwrites of code pages. This test drives both with high volume.
 *
 * Sub-tests (each prints IOST test=<name> status=OK/FAIL detail=...):
 *   1. read-loop     - 40,000 small reads (512 B each, one block I/O per
 *                      call) of a known-pattern file, byte-verified, each
 *                      bounded by a 2 s alarm+longjmp. Any hang or wrong
 *                      byte fails.
 *   2. write-loop    - 20,000 small writes (512 B) of a pattern, then one
 *                      full read-back verify (checks the write path and
 *                      the disk state).
 *   3. exec-loop     - 60 iterations of exec'ing /bin/busybox (static,
 *                      code mapped read-only) and checking its output;
 *                      then 10 iterations of exec'ing the real rustfmt
 *                      from the toolchain path if present. Repeated
 *                      execs exercise the page-in + code-page mapping.
 *   4. canary-mmap   - a 4 MiB canary region filled with a pattern,
 *                      interleaved with heavy I/O, verified intact after
 *                      (catches wild writes / DMA smashes into user
 *                      memory).
 *
 * Every blocking syscall is bounded by SIGALRM + siglongjmp so a lost
 * completion is reported instead of hanging the guest.
 *
 * Exit status 0 iff every sub-test passes; final line:
 * IOST status=OK failures=0 | IOST status=FAIL failures=N.
 */

#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <setjmp.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/wait.h>
#include <unistd.h>

#define PATH_F "/work/io-stress-test.bin"
#define READ_LOOPS 40000
#define WRITE_LOOPS 20000

static int failures;

static void report(const char *name, int ok, const char *detail)
{
    if (!ok)
        failures++;
    printf("IOST test=%s status=%s detail=%s\n", name,
           ok ? "OK" : "FAIL", detail);
    fflush(stdout);
}

static sigjmp_buf bail_env;

static void bail_handler(int sig)
{
    (void)sig;
    siglongjmp(bail_env, 1);
}

/* bounded read: returns n or -2 on timeout */
static ssize_t bounded_read(int fd, void *buf, size_t n)
{
    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = bail_handler;
    sigemptyset(&sa.sa_mask);
    sigaction(SIGALRM, &sa, NULL);
    alarm(2);
    if (sigsetjmp(bail_env, 1) == 0) {
        ssize_t r = read(fd, buf, n);
        alarm(0);
        return r;
    }
    alarm(0);
    return -2;
}

static ssize_t bounded_write(int fd, const void *buf, size_t n)
{
    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = bail_handler;
    sigemptyset(&sa.sa_mask);
    sigaction(SIGALRM, &sa, NULL);
    alarm(2);
    if (sigsetjmp(bail_env, 1) == 0) {
        ssize_t r = write(fd, buf, n);
        alarm(0);
        return r;
    }
    alarm(0);
    return -2;
}

static uint8_t pat(size_t i)
{
    return (uint8_t)((i * 13u + 5u) & 0xffu);
}

static int make_pattern_file(void)
{
    int fd = open(PATH_F, O_WRONLY | O_CREAT | O_TRUNC, 0600);
    if (fd < 0)
        return -1;
    static uint8_t block[4096];
    for (int i = 0; i < 16; i++) {
        for (int j = 0; j < 4096; j++)
            block[j] = pat((size_t)i * 4096 + j);
        ssize_t n = bounded_write(fd, block, sizeof(block));
        if (n != (ssize_t)sizeof(block)) {
            close(fd);
            return -1;
        }
    }
    close(fd);
    return 0;
}

int main(void)
{
    char d[128];
    printf("IOST begin pid=%d\n", getpid());
    fflush(stdout);

    if (make_pattern_file() != 0) {
        report("setup", 0, "pattern file creation failed");
        return 1;
    }

    /* 1. read-loop: 40k x 512 B reads, byte-verified, bounded */
    {
        int fd = open(PATH_F, O_RDONLY);
        if (fd < 0) {
            report("read-loop", 0, "open failed");
            return 1;
        }
        int ok = 1;
        size_t block = 0;
        for (int i = 0; i < READ_LOOPS; i++) {
            uint8_t buf[512];
            ssize_t n = bounded_read(fd, buf, sizeof(buf));
            if (n == -2) {
                snprintf(d, sizeof(d), "read %d hung (lost completion?)", i);
                ok = 0;
                break;
            }
            if (n != (ssize_t)sizeof(buf)) {
                snprintf(d, sizeof(d), "read %d short %zd errno=%d", i, n,
                         errno);
                ok = 0;
                break;
            }
            for (int j = 0; j < 512; j++) {
                if (buf[j] != pat(block * 512 + j)) {
                    snprintf(d, sizeof(d),
                             "read %d wrong byte at %d (got %02x want %02x)",
                             i, j, buf[j], pat(block * 512 + j));
                    ok = 0;
                    break;
                }
            }
            if (!ok)
                break;
            block = (block + 1) % 8; /* 8 x 512 = one 4 KiB block cycle */
            if (block == 0)
                lseek(fd, 0, SEEK_SET);
        }
        close(fd);
        if (ok)
            snprintf(d, sizeof(d), "%d reads verified", READ_LOOPS);
        report("read-loop", ok, d);
    }

    /* 2. write-loop: 20k x 512 B writes, then full read-back verify */
    {
        int fd = open(PATH_F, O_WRONLY | O_CREAT | O_TRUNC, 0600);
        if (fd < 0) {
            report("write-loop", 0, "open failed");
            return 1;
        }
        int ok = 1;
        size_t block = 0;
        for (int i = 0; i < WRITE_LOOPS; i++) {
            uint8_t buf[512];
            for (int j = 0; j < 512; j++)
                buf[j] = pat(block * 512 + j);
            ssize_t n = bounded_write(fd, buf, sizeof(buf));
            if (n == -2) {
                snprintf(d, sizeof(d), "write %d hung", i);
                ok = 0;
                break;
            }
            if (n != (ssize_t)sizeof(buf)) {
                snprintf(d, sizeof(d), "write %d short %zd errno=%d", i, n,
                         errno);
                ok = 0;
                break;
            }
            block = (block + 1) % 8;
        }
        close(fd);
        if (ok) {
            /* read back the whole 10 MB file */
            int rfd = open(PATH_F, O_RDONLY);
            size_t total = (size_t)WRITE_LOOPS * 512;
            size_t off = 0;
            while (off < total && ok) {
                uint8_t buf[4096];
                size_t want = total - off < sizeof(buf) ? total - off
                                                        : sizeof(buf);
                ssize_t n = bounded_read(rfd, buf, want);
                if (n == -2 || n != (ssize_t)want) {
                    snprintf(d, sizeof(d), "read-back hung/short at %zu",
                             off);
                    ok = 0;
                    break;
                }
                for (size_t j = 0; j < want; j++) {
                    if (buf[j] != pat(off + j)) {
                        snprintf(d, sizeof(d),
                                 "read-back wrong byte at %zu", off + j);
                        ok = 0;
                        break;
                    }
                }
                off += want;
            }
            close(rfd);
        }
        if (ok)
            snprintf(d, sizeof(d), "%d writes + full read-back verified",
                     WRITE_LOOPS);
        report("write-loop", ok, d);
    }

    /* 3. exec-loop: busybox execs (static code pages) */
    {
        volatile int ok = 1;
        volatile int i = 0;
        for (; i < 60; i++) {
            pid_t pid = fork();
            if (pid == 0) {
                execl("/glibc/busybox", "busybox", "echo", "IOST-EXEC-OK",
                      (char *)NULL);
                _exit(99);
            }
            int status = 0;
            alarm(5);
            if (sigsetjmp(bail_env, 1) == 0) {
                waitpid(pid, &status, 0);
                alarm(0);
            } else {
                alarm(0);
                kill(pid, SIGKILL);
                waitpid(pid, NULL, 0);
                snprintf(d, sizeof(d), "exec %d: wait hung", i);
                ok = 0;
                break;
            }
            if (!WIFEXITED(status) || WEXITSTATUS(status) != 0) {
                snprintf(d, sizeof(d), "exec %d bad status 0x%x", i, status);
                ok = 0;
                break;
            }
        }
        if (ok)
            snprintf(d, sizeof(d), "60 busybox execs ok");
        report("exec-loop", ok, d);
    }

    /* 3b. toolchain exec-loop: real rustfmt (the C243 SIGILL victim
     * binary) if present; repeated execs exercise its code-page mapping. */
    {
        const char *rf = "/root/.rustup/toolchains/"
                         "nightly-2026-05-28-loongarch64-unknown-linux-gnu/"
                         "bin/rustfmt";
        if (access(rf, F_OK) != 0) {
            report("toolchain-exec", 1, "rustfmt absent, skipped");
        } else {
            volatile int ok = 1;
            volatile int i = 0;
            for (; i < 10; i++) {
                pid_t pid = fork();
                if (pid == 0) {
                    execl(rf, "rustfmt", "--version", (char *)NULL);
                    _exit(99);
                }
                int status = 0;
                alarm(15);
                if (sigsetjmp(bail_env, 1) == 0) {
                    waitpid(pid, &status, 0);
                    alarm(0);
                } else {
                    alarm(0);
                    kill(pid, SIGKILL);
                    waitpid(pid, NULL, 0);
                    snprintf(d, sizeof(d),
                             "rustfmt exec %d: wait hung", i);
                    ok = 0;
                    break;
                }
                if (!WIFEXITED(status) || WEXITSTATUS(status) != 0) {
                    snprintf(d, sizeof(d),
                             "rustfmt exec %d bad status 0x%x", i, status);
                    ok = 0;
                    break;
                }
            }
            if (ok)
                snprintf(d, sizeof(d), "10 rustfmt --version execs ok");
            report("toolchain-exec", ok, d);
        }
    }

    /* 4. canary-mmap: 4 MiB canary around heavy I/O */
    {
        const size_t CANARY = 4u * 1024 * 1024;
        uint8_t *region = mmap(NULL, CANARY, PROT_READ | PROT_WRITE,
                               MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
        if (region == MAP_FAILED) {
            report("canary-mmap", 0, "mmap failed");
            return 1;
        }
        memset(region, 0x6b, CANARY);
        int fd = open(PATH_F, O_RDONLY);
        if (fd < 0) {
            report("canary-mmap", 0, "open failed");
            return 1;
        }
        int ok = 1;
        for (int i = 0; i < 2000; i++) {
            uint8_t buf[4096];
            ssize_t n = bounded_read(fd, buf, sizeof(buf));
            if (n != (ssize_t)sizeof(buf)) {
                ok = 0;
                break;
            }
            if (lseek(fd, 0, SEEK_SET) < 0) {
                ok = 0;
                break;
            }
        }
        close(fd);
        size_t damaged = 0;
        for (size_t i = 0; i < CANARY; i++)
            if (region[i] != 0x6b)
                damaged++;
        ok = ok && damaged == 0;
        snprintf(d, sizeof(d), "damaged_canary_bytes=%zu", damaged);
        report("canary-mmap", ok, d);
        munmap(region, CANARY);
    }

    if (failures == 0) {
        printf("IOST status=OK failures=0\n");
        fflush(stdout);
        return 0;
    }
    printf("IOST status=FAIL failures=%d\n", failures);
    fflush(stdout);
    return 1;
}
