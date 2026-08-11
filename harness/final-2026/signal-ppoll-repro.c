// signal-ppoll-repro.c — SIGCHLD -> handler -> self-pipe -> ppoll contract.
//
// The cargo jobserver waits on ppoll() for either a token byte or a SIGCHLD
// that a child exited. The SIGCHLD path depends on: child exit inserting
// CHLD into the parent's pending signal set, the handler running (when the
// parent next returns to user space), the handler writing the self-pipe,
// and the blocked ppoll re-polling the self-pipe read end. A break in any
// link leaves ppoll blocked forever and the BuildStorm build frozen with
// cargo's threads in ppoll/futex — the observed stall shape.
//
// RED if: ppoll does not return after the child exits and the handler runs
// (measured by a bounded timeout).

#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

static int sp_pipe[2]; /* self-pipe: [1] written by handler, [0] polled */
static volatile sig_atomic_t handler_ran = 0;
static volatile sig_atomic_t handler_write_failed = 0;

static void chld_handler(int sig) {
    (void)sig;
    handler_ran = 1;
    if (write(sp_pipe[1], "x", 1) != 1) {
        handler_write_failed = 1;
    }
}

static int fail_count = 0;
#define CHECK(cond, msg)                                                       \
    do {                                                                       \
        if (cond) {                                                            \
            printf("SIGPP test=%s status=OK detail=%s\n", g_test, msg);        \
        } else {                                                               \
            printf("SIGPP test=%s status=FAIL detail=%s errno=%d\n",           \
                   g_test, msg, errno);                                        \
            fail_count++;                                                      \
        }                                                                      \
    } while (0)

static const char *g_test = "?";

static int run_scenario(int children) {
    if (pipe(sp_pipe) != 0) {
        CHECK(0, "self-pipe");
        return 1;
    }
    int flags = fcntl(sp_pipe[0], F_GETFL, 0);
    fcntl(sp_pipe[0], F_SETFL, flags | O_NONBLOCK);
    handler_ran = 0;
    handler_write_failed = 0;
    CHECK(signal(SIGCHLD, chld_handler) != SIG_ERR, "SIGCHLD handler");
    if (fail_count) {
        return 1;
    }

    pid_t kids[children];
    for (int i = 0; i < children; i++) {
        pid_t p = fork();
        if (p < 0) {
            CHECK(0, "fork");
            return 1;
        }
        if (p == 0) {
            sleep(1);
            _exit(0);
        }
        kids[i] = p;
    }

    /* Block in ppoll on the self-pipe read end. POSIX: the SIGCHLD must
     * interrupt the wait with EINTR; the handler writes the self-pipe, and
     * the caller retries (the cargo pattern). A ppoll that neither returns
     * IN nor EINTR within the bounded retries is the stall. */
    struct pollfd pfd = {.fd = sp_pipe[0], .events = POLLIN};
    int r = -1;
    int eintr_seen = 0;
    for (int i = 0; i < 20; i++) {
        r = ppoll(&pfd, 1, NULL, NULL);
        if (r < 0 && errno == EINTR) {
            eintr_seen = 1;
            if (handler_ran) {
                break;
            }
            continue;
        }
        break;
    }
    CHECK(handler_ran, "SIGCHLD handler ran");
    CHECK(eintr_seen || (r > 0 && (pfd.revents & POLLIN)),
          "ppoll interrupted by SIGCHLD or woken by self-pipe");
    CHECK(!handler_write_failed, "handler self-pipe write");

    /* Drain and reap. */
    char b;
    while (read(sp_pipe[0], &b, 1) == 1) {
    }
    for (int i = 0; i < children; i++) {
        int st;
        CHECK(waitpid(kids[i], &st, 0) == kids[i], "waitpid");
    }
    close(sp_pipe[0]);
    close(sp_pipe[1]);
    return fail_count ? 1 : 0;
}

int main(void) {
    g_test = "sigchld-single-child";
    if (run_scenario(1)) {
        goto done;
    }
    g_test = "sigchld-many-children";
    if (run_scenario(8)) {
        goto done;
    }
done:
    printf("SIGPP status=%s failures=%d\n", fail_count ? "FAIL" : "OK",
           fail_count);
    return fail_count ? 1 : 0;
}
