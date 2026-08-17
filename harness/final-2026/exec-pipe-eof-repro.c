// exec-pipe-eof-repro.c — exec-inherited pipe write-end release contract.
//
// Cargo spawns each rustc via fork+exec; the rustc inherits the output-pipe
// write end, then execs the real binary. The pipe read end (held by cargo)
// must observe EOF only after EVERY inherited write-end copy is released —
// including copies held through exec and freed when the exec'd process
// exits. A stuck EOF means the exec path leaked an Arc<PipeSender> (or the
// exit path failed to release it) — the observed stall shape.
//
// RED if: after all children exec /bin/true and exit, the parent's read
// never returns EOF within a bounded poll.

#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

#define TOKENS 8
#define CHILDREN 8

static int fail_count = 0;
#define CHECK(cond, msg)                                                       \
    do {                                                                       \
        if (cond) {                                                            \
            printf("EXEPIPE test=%s status=OK detail=%s\n", g_test, msg);      \
        } else {                                                               \
            printf("EXEPIPE test=%s status=FAIL detail=%s errno=%d\n",         \
                   g_test, msg, errno);                                        \
            fail_count++;                                                      \
        }                                                                      \
    } while (0)

static const char *g_test = "?";

int main(int argc, char **argv) {
    (void)argc;
    (void)argv;
    g_test = "exec-inherited-writer-eof";
    int pipefd[2];
    CHECK(pipe(pipefd) == 0, "pipe created");
    if (fail_count) {
        goto done;
    }
    int rx = pipefd[0], tx = pipefd[1];

    char tokens[TOKENS];
    memset(tokens, 1, sizeof(tokens));
    CHECK(write(tx, tokens, sizeof(tokens)) == (ssize_t)sizeof(tokens),
          "token pool written");
    if (fail_count) {
        goto done;
    }

    pid_t kids[CHILDREN];
    for (int i = 0; i < CHILDREN; i++) {
        pid_t p = fork();
        if (p < 0) {
            CHECK(0, "fork");
            goto done;
        }
        if (p == 0) {
            /* Child: exec /bin/true (inherits tx), then exit. */
            char *argv0[] = {"/bin/true", NULL};
            char *envp[] = {NULL};
            execve("/bin/true", argv0, envp);
            _exit(99); /* exec failed */
        }
        kids[i] = p;
    }
    close(tx);

    /* Drain the token pool; every child's exec'd writer copy must be gone
     * once the children are reaped. */
    char b;
    int got = 0;
    for (int i = 0; i < TOKENS; i++) {
        ssize_t n = read(rx, &b, 1);
        if (n == 1) {
            got++;
        } else {
            break;
        }
    }
    CHECK(got == TOKENS, "tokens drained");

    for (int i = 0; i < CHILDREN; i++) {
        int st;
        CHECK(waitpid(kids[i], &st, 0) == kids[i], "waitpid");
    }

    /* After every writer is reaped+exec'd away, the next read is EOF. */
    int eof_seen = 0;
    for (int i = 0; i < TOKENS * 4; i++) {
        ssize_t n = read(rx, &b, 1);
        if (n == 0) {
            eof_seen = 1;
            break;
        }
        if (n < 0 && errno != EAGAIN && errno != EWOULDBLOCK) {
            break;
        }
    }
    CHECK(eof_seen, "EOF after exec'd children reaped");
    close(rx);

done:
    printf("EXEPIPE status=%s failures=%d\n", fail_count ? "FAIL" : "OK",
           fail_count);
    return fail_count ? 1 : 0;
}
