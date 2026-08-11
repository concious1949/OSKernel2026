/*
 * pipe-red-test.c — Minimal static C pipe reproducer.
 *
 * Build for guest: gcc -static -O2 -Wall -Wextra -Werror -o pipe-red-test pipe-red-test.c
 * Cross-compile (LA64): loongarch64-linux-gnu-gcc -static -O2 -Wall -Wextra -Werror ...
 * Cross-compile (RV64): riscv64-linux-gnu-gcc -static -O2 -Wall -Wextra -Werror ...
 *
 * Tests:
 *   A: pipe/fork/dup2/close then exec GNU grep — parent writes+closes, waits.
 *   B: pure pipe read (no grep) — writer exits, reader must see EOF.
 *   C: poll-based pipe read — verify POLLHUP (not POLLERR) on writer close.
 *   D: pipe with data AND writer close — poll must report IN|HUP together.
 */

#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/wait.h>
#include <sys/poll.h>
#include <signal.h>
#include <errno.h>
#include <time.h>

static int tests_run = 0;
static int tests_failed = 0;
static int tests_timeout = 0;

#define TEST_TIMEOUT_SEC 15

static void fail(const char *msg) {
    fprintf(stderr, "FAIL: %s (errno=%d %s)\n", msg, errno, strerror(errno));
    tests_failed++;
    tests_run++;
}

static void pass(const char *msg) {
    fprintf(stderr, "PASS: %s\n", msg);
    tests_run++;
}

static void timeout(const char *msg) {
    fprintf(stderr, "TIMEOUT: %s\n", msg);
    tests_timeout++;
    tests_failed++;
    tests_run++;
}

/* Wait for child with a deadline.  Returns child exit status, or -1 on timeout. */
static int wait_timeout(pid_t pid, int seconds) {
    time_t start = time(NULL);
    while (1) {
        int status;
        pid_t w = waitpid(pid, &status, WNOHANG);
        if (w == pid) {
            return status;
        }
        if (w < 0 && errno != EINTR) {
            return -1;
        }
        if (time(NULL) - start >= seconds) {
            kill(pid, SIGKILL);
            waitpid(pid, NULL, 0);
            return -1;
        }
        usleep(100000); /* 100ms */
    }
}

/*
 * Test A: pipe/fork/dup2/close → exec GNU grep.
 * Parent writes "hello\n" to the pipe, closes the write end, waits for grep.
 * Grep must match, exit 0, not hang.
 */
static void test_a_grep_pipe(void) {
    int pipefd[2];
    if (pipe(pipefd) < 0) { fail("A pipe"); return; }

    pid_t pid = fork();
    if (pid < 0) { fail("A fork"); close(pipefd[0]); close(pipefd[1]); return; }

    if (pid == 0) {
        /* Child: read from pipe, grep for "hello" */
        close(pipefd[1]);                 /* close write end */
        dup2(pipefd[0], STDIN_FILENO);    /* stdin = read end */
        close(pipefd[0]);
        /* Close all other fds > 2 to prevent fd leaks */
        for (int i = 3; i < 256; i++) close(i);
        execlp("grep", "grep", "hello", (char *)NULL);
        /* If execlp fails, try absolute paths */
        execl("/bin/grep", "grep", "hello", (char *)NULL);
        execl("/usr/bin/grep", "grep", "hello", (char *)NULL);
        _exit(127);
    }

    /* Parent */
    close(pipefd[0]); /* close read end — critical: parent must not hold reader */

    /* Write data */
    const char *msg = "hello\nworld\n";
    ssize_t w = write(pipefd[1], msg, strlen(msg));
    if (w != (ssize_t)strlen(msg)) {
        fprintf(stderr, "A write: wrote %zd expected %zu (errno=%d)\n", w, strlen(msg), errno);
    }

    /* Close write end — this should deliver EOF to grep */
    close(pipefd[1]);

    /* Wait for grep with timeout */
    int status = wait_timeout(pid, TEST_TIMEOUT_SEC);
    if (status < 0) {
        timeout("A grep-pipe: child did not exit");
    } else if (WIFEXITED(status) && WEXITSTATUS(status) == 0) {
        pass("A grep-pipe: grep matched and exited 0");
    } else if (WIFEXITED(status)) {
        fprintf(stderr, "  grep exit=%d\n", WEXITSTATUS(status));
        fail("A grep-pipe: unexpected exit code");
    } else if (WIFSIGNALED(status)) {
        fprintf(stderr, "  grep killed signal=%d\n", WTERMSIG(status));
        fail("A grep-pipe: killed by signal");
    }
}

/*
 * Test B: pure pipe read — parent writes data, exits.
 * Child reads until EOF, verifies read returns 0 at end.
 */
static void test_b_pure_pipe_read(void) {
    int pipefd[2];
    if (pipe(pipefd) < 0) { fail("B pipe"); return; }

    pid_t pid = fork();
    if (pid < 0) { fail("B fork"); close(pipefd[0]); close(pipefd[1]); return; }

    if (pid == 0) {
        /* Child: read from pipe until EOF */
        close(pipefd[1]);
        char buf[4096];
        ssize_t total = 0;
        int eof_seen = 0;
        while (1) {
            ssize_t n = read(pipefd[0], buf, sizeof(buf));
            if (n > 0) {
                total += n;
            } else if (n == 0) {
                eof_seen = 1;
                break;
            } else {
                fprintf(stderr, "B read error: errno=%d %s\n", errno, strerror(errno));
                break;
            }
        }
        close(pipefd[0]);
        if (!eof_seen) {
            fprintf(stderr, "B child: EOF not seen (total=%zd)\n", total);
            _exit(1);
        }
        if (total == 0) {
            fprintf(stderr, "B child: no data read\n");
            _exit(2);
        }
        _exit(0);
    }

    /* Parent */
    close(pipefd[0]);
    const char *msg = "test data for pipe read\n";
    ssize_t bw = write(pipefd[1], msg, strlen(msg));
    (void)bw;
    /* Close write end — must trigger EOF in child */
    close(pipefd[1]);

    int status = wait_timeout(pid, TEST_TIMEOUT_SEC);
    if (status < 0) {
        timeout("B pure-read: child hung waiting for EOF");
    } else if (WIFEXITED(status) && WEXITSTATUS(status) == 0) {
        pass("B pure-read: EOF received after writer close");
    } else if (WIFEXITED(status)) {
        fprintf(stderr, "  child exit=%d\n", WEXITSTATUS(status));
        fail("B pure-read: unexpected exit code");
    } else {
        fprintf(stderr, "  child signal=%d\n", WTERMSIG(status));
        fail("B pure-read: killed by signal");
    }
}

/*
 * Test C: poll-based pipe read — writer closes, poll must report HUP (not ERR).
 */
static void test_c_poll_hup(void) {
    int pipefd[2];
    if (pipe(pipefd) < 0) { fail("C pipe"); return; }

    pid_t pid = fork();
    if (pid < 0) { fail("C fork"); close(pipefd[0]); close(pipefd[1]); return; }

    if (pid == 0) {
        /* Child: reader */
        close(pipefd[1]);
        struct pollfd pfd;
        pfd.fd = pipefd[0];
        pfd.events = POLLIN;
        pfd.revents = 0;

        /* Poll — before writer closes, should timeout (no data, writer alive) */
        int ret = poll(&pfd, 1, 500);
        if (ret != 0) {
            fprintf(stderr, "C poll before close: ret=%d revents=0x%x (expected timeout)\n",
                    ret, (unsigned)pfd.revents);
        }

        /* Now wait for writer to close (parent signals via a short sleep) */
        /* Poll with moderate timeout — writer should close within 5 sec */
        ret = poll(&pfd, 1, 5000);
        if (ret < 0) {
            fprintf(stderr, "C poll error: %s\n", strerror(errno));
            _exit(1);
        }
        if (ret == 0) {
            fprintf(stderr, "C poll timeout: writer never closed?\n");
            _exit(2);
        }
        /* revents should contain POLLHUP (not POLLERR) when writer closes */
        fprintf(stderr, "C revents=0x%x POLLIN=%d POLLHUP=%d POLLERR=%d\n",
                (unsigned)pfd.revents,
                !!(pfd.revents & POLLIN),
                !!(pfd.revents & POLLHUP),
                !!(pfd.revents & POLLERR));

        if (pfd.revents & POLLHUP) {
            _exit(0);  /* correct behavior */
        }
        if (pfd.revents & POLLERR) {
            fprintf(stderr, "C got POLLERR (not POLLHUP)\n");
            _exit(3);
        }
        /* Neither HUP nor ERR — something else */
        if (pfd.revents & POLLIN) {
            /* Data available? Read it */
            char buf[256];
            ssize_t n = read(pipefd[0], buf, sizeof(buf));
            fprintf(stderr, "C got POLLIN, read %zd bytes\n", n);
            /* Now poll again for HUP */
            ret = poll(&pfd, 1, 2000);
            fprintf(stderr, "C after-read revents=0x%x\n", (unsigned)pfd.revents);
            _exit(pfd.revents & POLLHUP ? 0 : 4);
        }
        fprintf(stderr, "C unexpected revents=0x%x\n", (unsigned)pfd.revents);
        _exit(5);
    }

    /* Parent: writer — write data, sleep, then close */
    close(pipefd[0]);
    ssize_t cw = write(pipefd[1], "data", 4);
    (void)cw;
    sleep(1);
    close(pipefd[1]); /* close write end */

    int status = wait_timeout(pid, TEST_TIMEOUT_SEC);
    if (status < 0) {
        timeout("C poll-hup: child hung");
    } else if (WIFEXITED(status) && WEXITSTATUS(status) == 0) {
        pass("C poll-hup: poll reports POLLHUP on writer close");
    } else if (WIFEXITED(status)) {
        fprintf(stderr, "  child exit=%d\n", WEXITSTATUS(status));
        fail("C poll-hup: unexpected poll result (expected POLLHUP)");
    } else {
        fail("C poll-hup: child killed by signal");
    }
}

/*
 * Test D: pipe has data AND writer closes — poll must report IN|HUP together.
 * Reader sees data first, then HUP on next poll.
 */
static void test_d_data_plus_hup(void) {
    int pipefd[2];
    if (pipe(pipefd) < 0) { fail("D pipe"); return; }

    pid_t pid = fork();
    if (pid < 0) { fail("D fork"); close(pipefd[0]); close(pipefd[1]); return; }

    if (pid == 0) {
        /* Child: reader */
        close(pipefd[1]);
        struct pollfd pfd;
        pfd.fd = pipefd[0];
        pfd.events = POLLIN | POLLHUP;  /* explicitly ask for both */
        pfd.revents = 0;

        int ret = poll(&pfd, 1, 5000);
        if (ret <= 0) {
            fprintf(stderr, "D poll error/timeout: ret=%d errno=%d\n", ret, errno);
            _exit(1);
        }
        fprintf(stderr, "D first poll revents=0x%x IN=%d HUP=%d ERR=%d\n",
                (unsigned)pfd.revents,
                !!(pfd.revents & POLLIN),
                !!(pfd.revents & POLLHUP),
                !!(pfd.revents & POLLERR));

        /* Read available data */
        char buf[256];
        ssize_t n = read(pipefd[0], buf, sizeof(buf));
        fprintf(stderr, "D read %zd bytes\n", n);

        /* Poll again after draining data — should see HUP */
        ret = poll(&pfd, 1, 3000);
        fprintf(stderr, "D second poll revents=0x%x IN=%d HUP=%d ERR=%d\n",
                (unsigned)pfd.revents,
                !!(pfd.revents & POLLIN),
                !!(pfd.revents & POLLHUP),
                !!(pfd.revents & POLLERR));

        if (pfd.revents & POLLHUP) {
            _exit(0);
        }
        if (pfd.revents & POLLERR) {
            _exit(3);
        }
        _exit(4); /* unexpected */
    }

    /* Parent */
    close(pipefd[0]);
    ssize_t dw = write(pipefd[1], "hello", 5);
    (void)dw;
    /* Close write end WITH data still in pipe buffer */
    close(pipefd[1]);

    int status = wait_timeout(pid, TEST_TIMEOUT_SEC);
    if (status < 0) {
        timeout("D data+hup: child hung");
    } else if (WIFEXITED(status) && WEXITSTATUS(status) == 0) {
        pass("D data+hup: IN then HUP after drain");
    } else if (WIFEXITED(status)) {
        fprintf(stderr, "  child exit=%d\n", WEXITSTATUS(status));
        fail("D data+hup: unexpected poll result");
    } else {
        fail("D data+hup: child killed by signal");
    }
}

/*
 * Test E: Write to pipe with no reader — should get EPIPE/SIGPIPE.
 */
static void test_e_epipe(void) {
    int pipefd[2];
    if (pipe(pipefd) < 0) { fail("E pipe"); return; }

    /* Close read end immediately */
    close(pipefd[0]);

    /* Ignore SIGPIPE so we get EPIPE instead of death */
    signal(SIGPIPE, SIG_IGN);

    char buf[64] = "data";
    ssize_t ret = write(pipefd[1], buf, 4);
    int saved_errno = errno;

    if (ret < 0 && saved_errno == EPIPE) {
        pass("E EPIPE: write with no reader returns EPIPE");
    } else if (ret >= 0) {
        fprintf(stderr, "E write returned %zd (expected EPIPE)\n", ret);
        fail("E EPIPE: write should fail with EPIPE");
    } else {
        fprintf(stderr, "E write returned %zd errno=%d %s\n", ret, saved_errno, strerror(saved_errno));
        fail("E EPIPE: unexpected error");
    }
    close(pipefd[1]);
    signal(SIGPIPE, SIG_DFL);
}

int main(void) {
    fprintf(stderr, "=== pipe-red-test START ===\n");

    test_a_grep_pipe();
    test_b_pure_pipe_read();
    test_c_poll_hup();
    test_d_data_plus_hup();
    test_e_epipe();

    fprintf(stderr, "=== pipe-red-test END: run=%d fail=%d timeout=%d ===\n",
            tests_run, tests_failed, tests_timeout);

    return tests_failed > 0 ? 1 : 0;
}
