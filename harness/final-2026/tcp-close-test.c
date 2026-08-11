/*
 * Extended TCP close / EOF test — two-chunk delayed send + edge cases.
 *
 * Tests:
 *   A. Two-chunk delayed: server sends chunk1, sleeps 2s (well beyond 5
 *      empty_retries), sends chunk2, closes.  Client must receive all
 *      8192 bytes (chunk1+chunk2), then recv must return 0, then recv
 *      again must return 0.
 *   B. Nonblocking: connect, set NONBLOCK, recv with no data sent →
 *      must return -1 / EAGAIN (NOT 0).
 *   C. Nonblocking EOF: server sends data then closes; client reads data,
 *      sets NONBLOCK, then polls until recv returns 0 (EOF from FIN).
 *      EAGAIN is tolerated transiently but EOF must be observed within a
 *      bounded deadline.
 *
 * Usage:
 *   tcp-close-test                  — run all tests (forks server internally)
 *   tcp-close-test s PORT           — run as server on PORT
 *   tcp-close-test c PORT           — run as client, connect to 127.0.0.1:PORT
 *
 * Each test prints "TCP_TEST <name> PASS" or "TCP_TEST <name> FAIL: <reason>".
 * Exit 0 only when ALL tests pass.
 */

#ifndef _POSIX_C_SOURCE
#define _POSIX_C_SOURCE 200809L
#endif
#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <sys/select.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>

#define CHUNK_SIZE  4096
#define DEFAULT_PORT 19999

static int g_failures = 0;
static int g_passes   = 0;

static void fail(const char *test, const char *reason) {
    fprintf(stderr, "TCP_TEST %s FAIL: %s\n", test, reason);
    g_failures++;
}

static void pass(const char *test) {
    fprintf(stderr, "TCP_TEST %s PASS\n", test);
    g_passes++;
}

/* ---- write_all: loop until all bytes written or hard error ---- */
static ssize_t write_all(int fd, const void *buf, size_t count) {
    size_t total = 0;
    const char *p = (const char *)buf;
    while (total < count) {
        ssize_t n = write(fd, p + total, count - total);
        if (n < 0) {
            if (errno == EINTR)
                continue;
            return -1;
        }
        if (n == 0) {
            /* write returned 0 without error — should not happen for sockets */
            errno = EIO;
            return -1;
        }
        total += (size_t)n;
    }
    return (ssize_t)total;
}

/* ---- pipe-based handshake: server signals ready, client waits ---- */
static int handshake_wait(int pipe_fd, int timeout_sec) {
    fd_set rfds;
    FD_ZERO(&rfds);
    FD_SET(pipe_fd, &rfds);
    struct timeval tv;
    tv.tv_sec = timeout_sec;
    tv.tv_usec = 0;
    int ret = select(pipe_fd + 1, &rfds, NULL, NULL, &tv);
    if (ret <= 0)
        return -1;  /* timeout or error */
    char byte;
    if (read(pipe_fd, &byte, 1) != 1)
        return -1;
    return 0;
}

static void handshake_signal(int pipe_fd) {
    char byte = 'G';
    if (write(pipe_fd, &byte, 1) != 1) {
        /* best-effort; if this fails the client will time out */
    }
    close(pipe_fd);
}

/* ---- test A: two-chunk delayed server ---- */
static int run_server_a(int port, int ready_pipe) {
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) { perror("server socket");
        close(ready_pipe); return 1; }

    int opt = 1;
    if (setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &opt, sizeof(opt)) < 0) {
        perror("server setsockopt");
        close(fd); close(ready_pipe); return 1;
    }

    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_addr.s_addr = inet_addr("127.0.0.1");
    addr.sin_port = htons(port);

    if (bind(fd, (struct sockaddr *)&addr, sizeof(addr)) < 0) {
        perror("server bind");
        close(fd); close(ready_pipe); return 1;
    }
    if (listen(fd, 1) < 0) {
        perror("server listen");
        close(fd); close(ready_pipe); return 1;
    }
    fprintf(stderr, "[server-A] listening on 127.0.0.1:%d\n", port);

    /* Signal client that server is ready to accept */
    handshake_signal(ready_pipe);

    struct sockaddr_in client_addr;
    socklen_t client_len = sizeof(client_addr);
    int cfd = accept(fd, (struct sockaddr *)&client_addr, &client_len);
    if (cfd < 0) { perror("server accept");
        close(fd); return 1; }
    fprintf(stderr, "[server-A] accepted\n");

    /* Chunk 1: all 'A' */
    char *chunk1 = malloc(CHUNK_SIZE);
    if (!chunk1) { close(cfd); close(fd); return 1; }
    memset(chunk1, 'A', CHUNK_SIZE);
    ssize_t n1 = write_all(cfd, chunk1, CHUNK_SIZE);
    if (n1 < 0) { perror("server write chunk1"); }
    fprintf(stderr, "[server-A] wrote chunk1: %zd bytes\n", n1);
    free(chunk1);

    /* Sleep long enough that the client's recv loop exceeds the old
     * 5-yield empty_retries window.  2 seconds is far more than enough
     * on any scheduler. */
    fprintf(stderr, "[server-A] sleeping 2s (gap between chunks)...\n");
    sleep(2);

    /* Chunk 2: all 'B' */
    char *chunk2 = malloc(CHUNK_SIZE);
    if (!chunk2) { close(cfd); close(fd); return 1; }
    memset(chunk2, 'B', CHUNK_SIZE);
    ssize_t n2 = write_all(cfd, chunk2, CHUNK_SIZE);
    if (n2 < 0) { perror("server write chunk2"); }
    fprintf(stderr, "[server-A] wrote chunk2: %zd bytes\n", n2);
    free(chunk2);

    /* Close — this sends FIN */
    close(cfd);
    fprintf(stderr, "[server-A] closed client fd\n");
    close(fd);
    fprintf(stderr, "[server-A] done\n");
    return 0;
}

static int test_a_two_chunk_delayed(int port) {
    int saved_errno;
    int ready_pipe[2];
    if (pipe(ready_pipe) < 0) { fail("two-chunk", "pipe"); return 1; }

    /* Fork server */
    pid_t pid = fork();
    if (pid < 0) { fail("two-chunk", "fork");
        close(ready_pipe[0]); close(ready_pipe[1]); return 1; }
    if (pid == 0) {
        close(ready_pipe[0]);
        _exit(run_server_a(port, ready_pipe[1]));
    }

    /* Parent: close write end, wait for server ready signal */
    close(ready_pipe[1]);
    if (handshake_wait(ready_pipe[0], 10) < 0) {
        fail("two-chunk", "server did not signal ready (timeout/error)");
        close(ready_pipe[0]); kill(pid, SIGTERM); waitpid(pid, NULL, 0); return 1;
    }
    close(ready_pipe[0]);

    /* Client */
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) { saved_errno = errno;
        fail("two-chunk", "socket"); kill(pid, SIGTERM); waitpid(pid, NULL, 0); return 1; }

    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_port = htons(port);
    if (inet_pton(AF_INET, "127.0.0.1", &addr.sin_addr) <= 0) {
        saved_errno = errno;
        fail("two-chunk", "inet_pton"); close(fd); kill(pid, SIGTERM); waitpid(pid, NULL, 0); return 1;
    }

    fprintf(stderr, "[client-A] connecting...\n");
    if (connect(fd, (struct sockaddr *)&addr, sizeof(addr)) < 0) {
        saved_errno = errno;
        fail("two-chunk", "connect"); close(fd); kill(pid, SIGTERM); waitpid(pid, NULL, 0); return 1;
    }
    fprintf(stderr, "[client-A] connected, reading...\n");

    /* Read in a loop until EOF (recv returns 0) */
    char *buf = malloc(CHUNK_SIZE * 4);
    if (!buf) { fail("two-chunk", "malloc");
        close(fd); kill(pid, SIGTERM); waitpid(pid, NULL, 0); return 1; }
    size_t total = 0;
    int iterations = 0;

    while (1) {
        ssize_t n = recv(fd, buf + total, CHUNK_SIZE * 4 - total, 0);
        iterations++;
        if (n > 0) {
            total += n;
            fprintf(stderr, "[client-A] recv[%d]: %zd bytes (total=%zu)\n",
                    iterations, n, total);
        } else if (n == 0) {
            fprintf(stderr, "[client-A] recv[%d]: 0 (EOF) after %zu total bytes\n",
                    iterations, total);
            break;
        } else {
            saved_errno = errno;
            fprintf(stderr, "[client-A] recv[%d]: error n=%zd errno=%d\n",
                    iterations, n, saved_errno);
            fail("two-chunk", "recv error");
            free(buf); close(fd); kill(pid, SIGTERM); waitpid(pid, NULL, 0); return 1;
        }
    }

    /* Verify total bytes */
    if (total != CHUNK_SIZE * 2) {
        char reason[128];
        snprintf(reason, sizeof(reason),
                 "expected %d bytes, got %zu (chunk2 likely truncated by empty_retries EOF)",
                 CHUNK_SIZE * 2, total);
        fail("two-chunk", reason);
        free(buf); close(fd); kill(pid, SIGTERM); waitpid(pid, NULL, 0); return 1;
    }

    /* Verify chunk1 content (all 'A') */
    int content_ok = 1;
    size_t i;
    for (i = 0; i < CHUNK_SIZE; i++) {
        if (buf[i] != 'A') {
            char reason[128];
            snprintf(reason, sizeof(reason),
                     "chunk1 byte %zu: expected 'A' (0x41), got 0x%02x", i,
                     (unsigned char)buf[i]);
            fail("two-chunk", reason);
            content_ok = 0;
            break;
        }
    }

    /* Verify chunk2 content (all 'B') */
    if (content_ok) {
        for (i = 0; i < CHUNK_SIZE; i++) {
            if (buf[CHUNK_SIZE + i] != 'B') {
                char reason[128];
                snprintf(reason, sizeof(reason),
                         "chunk2 byte %zu: expected 'B' (0x42), got 0x%02x", i,
                         (unsigned char)buf[CHUNK_SIZE + i]);
                fail("two-chunk", reason);
                content_ok = 0;
                break;
            }
        }
    }

    /* Post-EOF recv BEFORE free(buf) — use-after-free fix */
    {
        char dummy[1];
        ssize_t n2 = recv(fd, dummy, sizeof(dummy), 0);
        if (n2 != 0) {
            char reason[128];
            snprintf(reason, sizeof(reason),
                     "post-EOF recv returned %zd (expected 0)", n2);
            fail("two-chunk", reason);
        } else {
            fprintf(stderr, "[client-A] post-EOF recv: 0 (correct)\n");
        }
    }

    free(buf);
    close(fd);

    int status;
    waitpid(pid, &status, 0);
    if (!WIFEXITED(status) || WEXITSTATUS(status) != 0) {
        fprintf(stderr, "[client-A] WARNING: server exited with status=%d\n", status);
    }

    if (content_ok && total == CHUNK_SIZE * 2)
        pass("two-chunk");
    return (content_ok && total == CHUNK_SIZE * 2) ? 0 : 1;
}

/* ---- test B: nonblocking recv on idle connection returns EAGAIN ---- */
static int test_b_nonblocking_eagain(int port) {
    int saved_errno;
    int ready_pipe[2];
    if (pipe(ready_pipe) < 0) { fail("nonblock-eagain", "pipe"); return 1; }

    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) { saved_errno = errno; fail("nonblock-eagain", "socket");
        close(ready_pipe[0]); close(ready_pipe[1]); return 1; }

    /* Set nonblocking before connect */
    int flags = fcntl(fd, F_GETFL, 0);
    if (flags < 0) { saved_errno = errno; fail("nonblock-eagain", "fcntl F_GETFL");
        close(fd); close(ready_pipe[0]); close(ready_pipe[1]); return 1; }
    if (fcntl(fd, F_SETFL, flags | O_NONBLOCK) < 0) {
        saved_errno = errno; fail("nonblock-eagain", "fcntl F_SETFL");
        close(fd); close(ready_pipe[0]); close(ready_pipe[1]); return 1;
    }

    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_port = htons(port);
    if (inet_pton(AF_INET, "127.0.0.1", &addr.sin_addr) <= 0) {
        saved_errno = errno;
        fail("nonblock-eagain", "inet_pton"); close(fd);
        close(ready_pipe[0]); close(ready_pipe[1]); return 1;
    }

    /* Start a server that accepts but sends nothing, then closes after delay */
    pid_t pid = fork();
    if (pid < 0) { fail("nonblock-eagain", "fork"); close(fd);
        close(ready_pipe[0]); close(ready_pipe[1]); return 1; }
    if (pid == 0) {
        close(ready_pipe[0]);
        int sfd = socket(AF_INET, SOCK_STREAM, 0);
        if (sfd < 0) { perror("child socket"); _exit(1); }
        int opt = 1;
        if (setsockopt(sfd, SOL_SOCKET, SO_REUSEADDR, &opt, sizeof(opt)) < 0)
            { perror("child setsockopt"); _exit(1); }
        struct sockaddr_in saddr;
        memset(&saddr, 0, sizeof(saddr));
        saddr.sin_family = AF_INET;
        saddr.sin_addr.s_addr = inet_addr("127.0.0.1");
        saddr.sin_port = htons(port);
        if (bind(sfd, (struct sockaddr *)&saddr, sizeof(saddr)) < 0)
            { perror("child bind"); _exit(1); }
        if (listen(sfd, 1) < 0)
            { perror("child listen"); _exit(1); }
        /* Signal client that server is listening */
        handshake_signal(ready_pipe[1]);
        struct sockaddr_in ca;
        socklen_t cl = sizeof(ca);
        int cfd = accept(sfd, (struct sockaddr *)&ca, &cl);
        if (cfd < 0) { perror("child accept"); _exit(1); }
        /* Hold the connection open with no data for 1 second */
        sleep(1);
        close(cfd);
        close(sfd);
        _exit(0);
    }

    /* Wait for server ready */
    close(ready_pipe[1]);
    if (handshake_wait(ready_pipe[0], 10) < 0) {
        fail("nonblock-eagain", "server did not signal ready");
        close(ready_pipe[0]); close(fd); kill(pid, SIGTERM); waitpid(pid, NULL, 0); return 1;
    }
    close(ready_pipe[0]);

    int ret = connect(fd, (struct sockaddr *)&addr, sizeof(addr));
    if (ret < 0 && errno != EINPROGRESS) {
        saved_errno = errno;
        fail("nonblock-eagain", "connect (nonblock)");
        close(fd); kill(pid, SIGTERM); waitpid(pid, NULL, 0); return 1;
    }

    /* Wait for connection to complete with select */
    {
        fd_set wfds;
        FD_ZERO(&wfds);
        FD_SET(fd, &wfds);
        struct timeval tv;
        tv.tv_sec = 5;
        tv.tv_usec = 0;
        int sel_ret = select(fd + 1, NULL, &wfds, NULL, &tv);
        if (sel_ret < 0) {
            saved_errno = errno;
            fail("nonblock-eagain", "select");
            close(fd); kill(pid, SIGTERM); waitpid(pid, NULL, 0); return 1;
        }
        if (sel_ret == 0) {
            fail("nonblock-eagain", "select timeout waiting for connect");
            close(fd); kill(pid, SIGTERM); waitpid(pid, NULL, 0); return 1;
        }
        /* Check SO_ERROR via getsockopt to confirm connection succeeded.
         * If the kernel does not support SO_ERROR, trust select() and
         * proceed — the subsequent recv will catch any real failure. */
        int so_error = 0;
        socklen_t so_len = sizeof(so_error);
        if (getsockopt(fd, SOL_SOCKET, SO_ERROR, &so_error, &so_len) == 0) {
            if (so_error != 0) {
                fail("nonblock-eagain", "connect failed (SO_ERROR != 0)");
                close(fd); kill(pid, SIGTERM); waitpid(pid, NULL, 0); return 1;
            }
        }
        /* else: kernel does not implement SO_ERROR — proceed optimistically */
    }

    /* Now recv with no data: must return -1 / EAGAIN, NOT 0 */
    char dummy[64];
    ssize_t n = recv(fd, dummy, sizeof(dummy), 0);
    saved_errno = errno;  /* save immediately after recv */

    if (n == 0) {
        fail("nonblock-eagain",
             "recv returned 0 (false EOF) on connection with no data and no FIN");
        close(fd); kill(pid, SIGTERM); waitpid(pid, NULL, 0); return 1;
    }
    if (n < 0 && (saved_errno == EAGAIN || saved_errno == EWOULDBLOCK)) {
        fprintf(stderr, "[client-B] nonblock recv: EAGAIN (correct)\n");
        pass("nonblock-eagain");
    } else if (n < 0) {
        char reason[128];
        snprintf(reason, sizeof(reason),
                 "recv returned errno=%d (expected EAGAIN=%d)",
                 saved_errno, EAGAIN);
        fail("nonblock-eagain", reason);
    } else {
        char reason[128];
        snprintf(reason, sizeof(reason),
                 "recv returned %zd bytes but no data was sent", n);
        fail("nonblock-eagain", reason);
    }

    close(fd);
    kill(pid, SIGTERM);
    waitpid(pid, NULL, 0);
    return (n < 0 && (saved_errno == EAGAIN || saved_errno == EWOULDBLOCK)) ? 0 : 1;
}

/* ---- test C: nonblocking recv after FIN returns 0 ---- */
static int test_c_nonblocking_eof(int port) {
    int saved_errno;
    int ready_pipe[2];
    if (pipe(ready_pipe) < 0) { fail("nonblock-eof", "pipe"); return 1; }

    pid_t pid = fork();
    if (pid < 0) { fail("nonblock-eof", "fork");
        close(ready_pipe[0]); close(ready_pipe[1]); return 1; }
    if (pid == 0) {
        close(ready_pipe[0]);
        /* Server: accept, send a bit of data, close immediately */
        int sfd = socket(AF_INET, SOCK_STREAM, 0);
        if (sfd < 0) _exit(1);
        int opt = 1;
        if (setsockopt(sfd, SOL_SOCKET, SO_REUSEADDR, &opt, sizeof(opt)) < 0)
            _exit(1);
        struct sockaddr_in saddr;
        memset(&saddr, 0, sizeof(saddr));
        saddr.sin_family = AF_INET;
        saddr.sin_addr.s_addr = inet_addr("127.0.0.1");
        saddr.sin_port = htons(port);
        if (bind(sfd, (struct sockaddr *)&saddr, sizeof(saddr)) < 0)
            _exit(1);
        if (listen(sfd, 1) < 0)
            _exit(1);
        /* Signal client that server is listening */
        handshake_signal(ready_pipe[1]);
        struct sockaddr_in ca;
        socklen_t cl = sizeof(ca);
        int cfd = accept(sfd, (struct sockaddr *)&ca, &cl);
        if (cfd < 0) _exit(1);
        const char *msg = "data-before-fin";
        if (write_all(cfd, msg, strlen(msg)) < 0)
            _exit(1);
        close(cfd); /* sends FIN */
        close(sfd);
        _exit(0);
    }

    /* Wait for server ready */
    close(ready_pipe[1]);
    if (handshake_wait(ready_pipe[0], 10) < 0) {
        fail("nonblock-eof", "server did not signal ready");
        close(ready_pipe[0]); kill(pid, SIGTERM); waitpid(pid, NULL, 0); return 1;
    }
    close(ready_pipe[0]);

    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) { saved_errno = errno; fail("nonblock-eof", "socket");
        kill(pid, SIGTERM); waitpid(pid, NULL, 0); return 1; }

    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_port = htons(port);
    if (inet_pton(AF_INET, "127.0.0.1", &addr.sin_addr) <= 0) {
        saved_errno = errno;
        fail("nonblock-eof", "inet_pton"); close(fd);
        kill(pid, SIGTERM); waitpid(pid, NULL, 0); return 1;
    }
    if (connect(fd, (struct sockaddr *)&addr, sizeof(addr)) < 0) {
        saved_errno = errno;
        fail("nonblock-eof", "connect"); close(fd);
        kill(pid, SIGTERM); waitpid(pid, NULL, 0); return 1;
    }

    /* Read data first (blocking) */
    char buf[256];
    ssize_t n = recv(fd, buf, sizeof(buf), 0);
    if (n <= 0) {
        saved_errno = errno;
        fail("nonblock-eof", "initial recv failed"); close(fd);
        kill(pid, SIGTERM); waitpid(pid, NULL, 0); return 1;
    }
    fprintf(stderr, "[client-C] received %zd bytes of data\n", n);

    /* Now set nonblocking */
    int flags = fcntl(fd, F_GETFL, 0);
    if (flags < 0) { saved_errno = errno; fail("nonblock-eof", "fcntl F_GETFL");
        close(fd); kill(pid, SIGTERM); waitpid(pid, NULL, 0); return 1; }
    if (fcntl(fd, F_SETFL, flags | O_NONBLOCK) < 0) {
        saved_errno = errno; fail("nonblock-eof", "fcntl F_SETFL");
        close(fd); kill(pid, SIGTERM); waitpid(pid, NULL, 0); return 1;
    }

    /* Poll for EOF: allow transient EAGAIN but must eventually see 0.
     * Server has already sent FIN (close was called before we set NONBLOCK),
     * but the FIN might not have arrived yet.  Poll with bounded deadline. */
    {
        int eof_ok = 0;
        int deadline = 5; /* seconds */
        for (int attempt = 0; attempt < deadline * 10; attempt++) {
            n = recv(fd, buf, sizeof(buf), 0);
            if (n == 0) {
                fprintf(stderr, "[client-C] nonblock recv after FIN: 0"
                        " (correct EOF, attempt %d)\n", attempt + 1);
                eof_ok = 1;
                break;
            } else if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
                fprintf(stderr, "[client-C] nonblock recv: EAGAIN"
                        " (transient, attempt %d)\n", attempt + 1);
                usleep(100000); /* 100ms backoff */
                continue;
            } else if (n < 0) {
                saved_errno = errno;
                char reason[128];
                snprintf(reason, sizeof(reason),
                         "nonblock recv after FIN returned errno=%d,"
                         " expected 0 (EOF)", saved_errno);
                fail("nonblock-eof", reason);
                close(fd); kill(pid, SIGTERM); waitpid(pid, NULL, 0); return 1;
            } else {
                char reason[128];
                snprintf(reason, sizeof(reason),
                         "nonblock recv after FIN returned %zd bytes,"
                         " expected 0", n);
                fail("nonblock-eof", reason);
                close(fd); kill(pid, SIGTERM); waitpid(pid, NULL, 0); return 1;
            }
        }
        if (!eof_ok) {
            fail("nonblock-eof",
                 "timed out waiting for EOF after server close");
            close(fd); kill(pid, SIGTERM); waitpid(pid, NULL, 0); return 1;
        }
        pass("nonblock-eof");
    }

    close(fd);
    waitpid(pid, NULL, 0);
    return 0;
}

/* ---- server mode (manual testing) ---- */
static int run_server_manual(int port) {
    int ready_pipe[2];
    /* For manual server, create a dummy pipe just to keep the interface */
    if (pipe(ready_pipe) < 0) { perror("pipe"); return 1; }
    close(ready_pipe[0]);
    return run_server_a(port, ready_pipe[1]);
}

/* ---- client mode (manual testing) ---- */
static int run_client_manual(int port) {
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) { perror("socket"); return 1; }

    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_port = htons(port);
    if (inet_pton(AF_INET, "127.0.0.1", &addr.sin_addr) <= 0) {
        perror("inet_pton"); close(fd); return 1;
    }

    fprintf(stderr, "connecting to 127.0.0.1:%d...\n", port);
    if (connect(fd, (struct sockaddr *)&addr, sizeof(addr)) < 0) {
        perror("connect"); close(fd); return 1;
    }
    fprintf(stderr, "connected, reading...\n");

    size_t total = 0;
    char buf[8192];
    while (1) {
        ssize_t n = recv(fd, buf + total, sizeof(buf) - total, 0);
        if (n > 0) {
            total += n;
            fprintf(stderr, "recv: %zd bytes (total=%zu)\n", n, total);
        } else if (n == 0) {
            fprintf(stderr, "recv: 0 (EOF), total=%zu\n", total);
            break;
        } else {
            perror("recv");
            close(fd); return 1;
        }
    }

    /* Post-EOF recv */
    {
        char dummy[1];
        ssize_t n2 = recv(fd, dummy, sizeof(dummy), 0);
        fprintf(stderr, "post-EOF recv: %zd (expected 0)\n", n2);
    }

    close(fd);
    return (total == CHUNK_SIZE * 2) ? 0 : 1;
}

/* ---- main ---- */
int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IONBF, 0);
    setvbuf(stderr, NULL, _IONBF, 0);

    const char *mode = (argc > 1) ? argv[1] : "all";
    int port = (argc > 2) ? atoi(argv[2]) : DEFAULT_PORT;

    if (strcmp(mode, "s") == 0 || strcmp(mode, "server") == 0) {
        return run_server_manual(port);
    }
    if (strcmp(mode, "c") == 0 || strcmp(mode, "client") == 0) {
        return run_client_manual(port);
    }

    /* "all" or default: run the full suite */
    fprintf(stderr, "=== TCP close/EOF test suite ===\n\n");

    /* Test A: two-chunk delayed (the key red→green case) */
    fprintf(stderr, "--- Test A: two-chunk delayed send ---\n");
    test_a_two_chunk_delayed(port);
    fprintf(stderr, "\n");

    /* Test B: nonblocking recv → EAGAIN.  Use a port far from the
     * default range so the kernel's ephemeral-port allocator does not
     * collide with it. */
    fprintf(stderr, "--- Test B: nonblocking recv → EAGAIN ---\n");
    test_b_nonblocking_eagain(port + 1000);
    fprintf(stderr, "\n");

    /* Test C: nonblocking recv → EOF after FIN */
    fprintf(stderr, "--- Test C: nonblocking recv → EOF after FIN ---\n");
    test_c_nonblocking_eof(port + 2000);
    fprintf(stderr, "\n");

    /* Summary */
    fprintf(stderr, "=== Results: %d PASS, %d FAIL ===\n", g_passes, g_failures);
    return g_failures > 0 ? 1 : 0;
}
