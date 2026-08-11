/* Minimal popen test - static compile, no libc startup complexity */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(int argc, char **argv) {
    const char *cmd = argc > 1 ? argv[1] : "echo 3628800";

    /* Force unbuffered stdout so output is visible immediately */
    setvbuf(stdout, NULL, _IONBF, 0);
    setvbuf(stderr, NULL, _IONBF, 0);

    fprintf(stdout, "POPEN_TEST START cmd=%s\n", cmd);
    fflush(stdout);

    FILE *pipe = popen(cmd, "r");
    if (!pipe) {
        fprintf(stdout, "POPEN_TEST FAIL: popen returned NULL\n");
        fflush(stdout);
        return 1;
    }
    fprintf(stdout, "POPEN_TEST popen OK\n");
    fflush(stdout);

    char buffer[4096];
    int total = 0;
    while (fgets(buffer, sizeof(buffer), pipe)) {
        fprintf(stdout, "POPEN_TEST LINE: %s", buffer);
        fflush(stdout);
        total++;
    }

    int status = pclose(pipe);
    fprintf(stdout, "POPEN_TEST DONE lines=%d pclose_status=%d\n", total, status);
    fflush(stdout);
    return 0;
}
