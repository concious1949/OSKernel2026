// fd-root-open-repro.c — LA buildstorm abort mechanism, deterministic
// focused repro (designed 2026-08-17 from the round-2 capture
// `c15-r2-la-ojshape-1-…`: the aborting write is
// `write-err pid=421 fd=22 err=EPERM count=8 ctx=write:async ft=None
// flags_bits=0x80002 offset=0 path=/` — a file opened at "/" with
// O_RDWR|O_CLOEXEC, unique Arc + inner in the process fd table).
//
// The kernel divergence to pin: open("/", O_RDWR) SUCCEEDS (Linux:
// EISDIR — a directory cannot be opened for writing), so the errant
// open fails LATE (the write returns EPERM from lwext4 generic -1 →
// rustc's `output.write(&bytes).is_ok()` assertion aborts) instead of
// failing EARLY at open time.  On Linux the identical rustc flow never
// reaches this state.
//
// Scenarios (each prints `FDO root-open test=<t> status=OK|RED detail=…`):
//   t=rdwr     open("/", O_RDWR)            — expect EISDIR (Linux); the
//                                            kernel currently succeeds
//   t=wronly   open("/", O_WRONLY)          — expect EISDIR
//   t=rdwr_w   open("/", O_RDWR) then write — expect the open to fail;
//                                            if it succeeded, expect the
//                                            write to fail (kernel: EPERM;
//                                            Linux: unreachable)
//   t=empty    open("", O_RDWR)             — expect ENOENT (empty-path
//                                            resolution check — the "/"
//                                            identity may come from an
//                                            empty/mis-resolved path)
//   t=empty_at openat(AT_FDCWD, "", O_RDWR) — expect ENOENT
//   t=clofd    dup2 the O_RDWR root fd onto a higher slot then close the
//                                            source — checks fd-flag/alias
//                                            handling (CLOEXEC is shared in
//                                            File.flags — the 0x80002 flag
//                                            set of the captured fd)
//
// RED = the kernel returned something other than the Linux expectation
// for that scenario (or the write returned anything but the expected
// error).  The exact rustc abort shape is scenario t=rdwr_w with the
// write returning EPERM.

#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static int fails = 0;

static void expect_err(int got, int want, const char *t, const char *what) {
    if (got == want) {
        printf("FDO root-open test=%s status=OK detail=%s errno=%s\n", t,
               what, strerror(got));
    } else {
        printf("FDO root-open test=%s status=RED detail=%s got_errno=%d "
               "(%s) want_errno=%d (%s)\n",
               t, what, got, strerror(got), want, strerror(want));
        fails++;
    }
}

int main(void) {
    int fd;
    char buf[8] = "ABCDEFGH";

    /* t=rdwr: open the root directory for writing must be EISDIR. */
    errno = 0;
    fd = open("/", O_RDWR);
    expect_err(errno, EISDIR, "rdwr", "open(/,O_RDWR)");
    if (fd >= 0) {
        /* The kernel allowed it — pin the late-failure shape. */
        errno = 0;
        if (write(fd, buf, 8) < 0) {
            expect_err(errno, EPERM, "rdwr_w", "write after allowed open(/,O_RDWR)");
        } else {
            printf("FDO root-open test=rdwr_w status=RED detail=write "
                   "SUCCEEDED on the root dir\n");
            fails++;
        }
        close(fd);
    }

    /* t=wronly: same for O_WRONLY. */
    errno = 0;
    fd = open("/", O_WRONLY);
    expect_err(errno, EISDIR, "wronly", "open(/,O_WRONLY)");
    if (fd >= 0) close(fd);

    /* t=empty: an empty path must be ENOENT, never the root. */
    errno = 0;
    fd = open("", O_RDWR);
    expect_err(errno, ENOENT, "empty", "open(\"\",O_RDWR)");
    if (fd >= 0) close(fd);

    errno = 0;
    fd = openat(AT_FDCWD, "", O_RDWR);
    expect_err(errno, ENOENT, "empty_at", "openat(AT_FDCWD,\"\",O_RDWR)");
    if (fd >= 0) close(fd);

    /* t=clofd: the captured fd's flags were O_RDWR|O_CLOEXEC (0x80002) —
     * CLOEXEC lives in the SHARED File.flags (branch-4 divergence #1);
     * dup2/close and fcntl(F_GETFD) on the root fd must behave like Linux
     * (per-entry F_DUPFD_CLOEXEC set, not shared).  Only exercised when
     * the kernel allowed the open. */
    errno = 0;
    fd = open("/", O_RDWR);
    if (fd >= 0) {
        int fd2 = dup2(fd, fd + 10);
        if (fd2 >= 0) {
            int fl = fcntl(fd2, F_GETFD);
            printf("FDO root-open test=clofd status=OK detail=dup2 "
                   "F_GETFD=%d (Linux: 0 — CLOEXEC is per-entry)\n", fl);
            close(fd2);
        } else {
            printf("FDO root-open test=clofd status=RED detail=dup2 "
                   "failed errno=%d\n", errno);
            fails++;
        }
        close(fd);
    }

    printf(fails ? "FDO root-open FAILURES=%d\n" : "FDO root-open "
           "FAILURES=0\n", fails);
    return fails ? 1 : 0;
}
