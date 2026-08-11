/* Minimal HTTP client test - tests basic socket + HTTP round-trip */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>

int main(int argc, char **argv) {
    const char *host = argc > 1 ? argv[1] : "127.0.0.1";
    int port = argc > 2 ? atoi(argv[2]) : 8080;
    const char *prompt = argc > 3 ? argv[3] : "Calculate factorial of 10 using bash";

    setvbuf(stdout, NULL, _IONBF, 0);
    setvbuf(stderr, NULL, _IONBF, 0);

    fprintf(stdout, "HTTP_TEST START host=%s port=%d\n", host, port);
    fprintf(stdout, "HTTP_TEST prompt=%s\n", prompt);

    /* Build JSON body */
    char body[4096];
    snprintf(body, sizeof(body),
        "{\"model\":\"test-model\",\"messages\":["
        "{\"role\":\"system\",\"content\":\"You are a helpful assistant.\"},"
        "{\"role\":\"user\",\"content\":\"%s\"}]}", prompt);

    int sock = socket(AF_INET, SOCK_STREAM, 0);
    if (sock < 0) {
        fprintf(stdout, "HTTP_TEST FAIL: socket() error\n");
        return 1;
    }
    fprintf(stdout, "HTTP_TEST socket OK fd=%d\n", sock);

    struct sockaddr_in server;
    memset(&server, 0, sizeof(server));
    server.sin_family = AF_INET;
    server.sin_port = htons(port);
    if (inet_pton(AF_INET, host, &server.sin_addr) <= 0) {
        fprintf(stdout, "HTTP_TEST FAIL: inet_pton error\n");
        close(sock);
        return 1;
    }

    fprintf(stdout, "HTTP_TEST connecting to %s:%d...\n", host, port);
    if (connect(sock, (struct sockaddr *)&server, sizeof(server)) < 0) {
        fprintf(stdout, "HTTP_TEST FAIL: connect error\n");
        close(sock);
        return 1;
    }
    fprintf(stdout, "HTTP_TEST connect OK\n");

    /* Build HTTP request */
    char request[8192];
    snprintf(request, sizeof(request),
        "POST /v1/chat/completions HTTP/1.1\r\n"
        "Host: %s:%d\r\n"
        "Content-Type: application/json\r\n"
        "Content-Length: %zu\r\n"
        "Connection: close\r\n"
        "\r\n"
        "%s", host, port, strlen(body), body);

    fprintf(stdout, "HTTP_TEST sending request (%zu bytes)...\n", strlen(request));
    ssize_t sent = send(sock, request, strlen(request), 0);
    fprintf(stdout, "HTTP_TEST sent=%zd\n", sent);

    /* Read response */
    fprintf(stdout, "HTTP_TEST reading response...\n");
    char buffer[4096];
    int total = 0;
    ssize_t n;
    while ((n = recv(sock, buffer, sizeof(buffer) - 1, 0)) > 0) {
        buffer[n] = '\0';
        fprintf(stdout, "HTTP_TEST RECV[%d]: %s\n", total, buffer);
        total++;
    }
    fprintf(stdout, "HTTP_TEST recv done: n=%zd total_chunks=%d\n", n, total);

    close(sock);
    fprintf(stdout, "HTTP_TEST DONE\n");
    return 0;
}
