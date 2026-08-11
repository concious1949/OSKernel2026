/*
 * guest_socket_test.c — Deterministic socket-option and UDP lifecycle test
 *
 * This is the N1 red-capable reproducer.  It runs inside the QEMU guest under
 * the kernel being tested and reports PASS/FAIL for each case.  It exits 0
 * only if every case passes; any failure → exit 1.
 *
 * Cross-compile (RV64, static):
 *   riscv64-linux-gnu-gcc -static -O2 -Wall -Wextra -Werror -pedantic \
 *       -o guest_socket_test_rv guest_socket_test.c
 *
 * Cross-compile (LA64, static):
 *   loongarch64-linux-gnu-gcc -static -O2 -Wall -Wextra -Werror -pedantic \
 *       -o guest_socket_test_la guest_socket_test.c
 *
 * Run inside QEMU guest:
 *   ./guest_socket_test_rv
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <unistd.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>

/*
 * Numeric constants — Linux kernel ABI values.
 * Use #ifndef guards to avoid redefinition warnings when the host libc
 * already defines them in <netinet/in.h> or <netinet/tcp.h>.
 */
#ifndef SOL_SOCKET
#define SOL_SOCKET       1
#endif
#ifndef IPPROTO_IP
#define IPPROTO_IP       0
#endif
#ifndef IPPROTO_TCP
#define IPPROTO_TCP      6
#endif
#ifndef IPPROTO_UDP
#define IPPROTO_UDP     17
#endif

#ifndef SO_REUSEADDR
#define SO_REUSEADDR     2
#endif
#ifndef SO_ERROR
#define SO_ERROR         4
#endif
#ifndef SO_SNDBUF
#define SO_SNDBUF        7
#endif
#ifndef SO_RCVBUF
#define SO_RCVBUF        8
#endif

#ifndef TCP_NODELAY
#define TCP_NODELAY      1
#endif
#ifndef TCP_WINDOW_CLAMP
#define TCP_WINDOW_CLAMP 10
#endif
#ifndef TCP_CONGESTION
#define TCP_CONGESTION   13
#endif

#ifndef UDP_CORK
#define UDP_CORK         1
#endif
#ifndef IP_TOS
#define IP_TOS           1
#endif

#define TEST_PORT 5001

static int failures = 0;
static int passes = 0;

static void check(const char *name, int cond) {
    if (cond) {
        printf("  PASS: %s\n", name);
        passes++;
    } else {
        printf("  FAIL: %s\n", name);
        failures++;
    }
}

/* ---- Socket option tests ---- */

static void test_sol_socket_options(int fd, const char *label) {
    int rc, optval;
    socklen_t optlen;

    printf("[SOL_SOCKET] %s fd=%d\n", label, fd);

    /* SO_REUSEADDR set */
    optval = 1;
    rc = setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &optval, sizeof(optval));
    check("setsockopt SO_REUSEADDR succeeds", rc == 0);

    /* SO_REUSEADDR get */
    optval = 99; optlen = sizeof(optval);
    rc = getsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &optval, &optlen);
    check("getsockopt SO_REUSEADDR succeeds", rc == 0);
    check("SO_REUSEADDR value is 1", rc == 0 && optval == 1);
    check("SO_REUSEADDR len is 4", rc == 0 && optlen == 4);

    /* SO_SNDBUF set */
    optval = 131071;
    rc = setsockopt(fd, SOL_SOCKET, SO_SNDBUF, &optval, sizeof(optval));
    check("setsockopt SO_SNDBUF succeeds", rc == 0);

    /* SO_SNDBUF get — value should be at least what we set (Linux doubles it) */
    optval = 0; optlen = sizeof(optval);
    rc = getsockopt(fd, SOL_SOCKET, SO_SNDBUF, &optval, &optlen);
    check("getsockopt SO_SNDBUF succeeds", rc == 0);
    check("SO_SNDBUF value >= 131071", rc == 0 && optval >= 131071);

    /* SO_RCVBUF set */
    optval = 131071;
    rc = setsockopt(fd, SOL_SOCKET, SO_RCVBUF, &optval, sizeof(optval));
    check("setsockopt SO_RCVBUF succeeds", rc == 0);

    /* SO_RCVBUF get */
    optval = 0; optlen = sizeof(optval);
    rc = getsockopt(fd, SOL_SOCKET, SO_RCVBUF, &optval, &optlen);
    check("getsockopt SO_RCVBUF succeeds", rc == 0);
    check("SO_RCVBUF value >= 131071", rc == 0 && optval >= 131071);

    /* SO_ERROR get */
    optval = 99; optlen = sizeof(optval);
    rc = getsockopt(fd, SOL_SOCKET, SO_ERROR, &optval, &optlen);
    check("getsockopt SO_ERROR succeeds", rc == 0);
    check("SO_ERROR value is 0 (no error)", rc == 0 && optval == 0);

    /* Unsupported SOL option → ENOPROTOOPT */
    optval = 1; optlen = sizeof(optval);
    rc = getsockopt(fd, SOL_SOCKET, 0xFFFF, &optval, &optlen);
    check("getsockopt unsupported SOL option → ENOPROTOOPT",
          rc == -1 && errno == ENOPROTOOPT);

    optval = 1;
    rc = setsockopt(fd, SOL_SOCKET, 0xFFFF, &optval, sizeof(optval));
    check("setsockopt unsupported SOL option → ENOPROTOOPT",
          rc == -1 && errno == ENOPROTOOPT);
}

static void test_tcp_level_options(int fd) {
    int rc, optval;
    socklen_t optlen;

    printf("[IPPROTO_TCP] fd=%d\n", fd);

    /* TCP_NODELAY set */
    optval = 1;
    rc = setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &optval, sizeof(optval));
    check("setsockopt TCP_NODELAY succeeds", rc == 0);

    /* TCP_NODELAY get */
    optval = 99; optlen = sizeof(optval);
    rc = getsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &optval, &optlen);
    check("getsockopt TCP_NODELAY succeeds", rc == 0);
    check("TCP_NODELAY value is 1", rc == 0 && optval == 1);

    /* Unsupported TCP option → ENOPROTOOPT */
    optval = 1; optlen = sizeof(optval);
    rc = getsockopt(fd, IPPROTO_TCP, 0xFF, &optval, &optlen);
    check("getsockopt unsupported TCP option → ENOPROTOOPT",
          rc == -1 && errno == ENOPROTOOPT);

    optval = 1;
    rc = setsockopt(fd, IPPROTO_TCP, 0xFF, &optval, sizeof(optval));
    check("setsockopt unsupported TCP option → ENOPROTOOPT",
          rc == -1 && errno == ENOPROTOOPT);
}

static void test_udp_level_options(int fd) {
    int rc, optval;
    socklen_t optlen;

    printf("[IPPROTO_UDP] fd=%d\n", fd);

    /* UDP_CORK set */
    optval = 1;
    rc = setsockopt(fd, IPPROTO_UDP, UDP_CORK, &optval, sizeof(optval));
    check("setsockopt UDP_CORK succeeds", rc == 0);

    /* UDP_CORK get */
    optval = 99; optlen = sizeof(optval);
    rc = getsockopt(fd, IPPROTO_UDP, UDP_CORK, &optval, &optlen);
    check("getsockopt UDP_CORK succeeds", rc == 0);
    check("UDP_CORK value is 1", rc == 0 && optval == 1);

    /* Unsupported UDP option → ENOPROTOOPT */
    optval = 1; optlen = sizeof(optval);
    rc = getsockopt(fd, IPPROTO_UDP, 0xFF, &optval, &optlen);
    check("getsockopt unsupported UDP option → ENOPROTOOPT",
          rc == -1 && errno == ENOPROTOOPT);
}

static void test_ip_level_options(int fd, const char *label) {
    int rc, optval;
    socklen_t optlen;

    printf("[IPPROTO_IP] %s fd=%d\n", label, fd);

    /* IP_TOS set */
    optval = 0x10;
    rc = setsockopt(fd, IPPROTO_IP, IP_TOS, &optval, sizeof(optval));
    check("setsockopt IP_TOS succeeds", rc == 0);

    /* IP_TOS get */
    optval = 99; optlen = sizeof(optval);
    rc = getsockopt(fd, IPPROTO_IP, IP_TOS, &optval, &optlen);
    check("getsockopt IP_TOS succeeds", rc == 0);
    check("IP_TOS value is 0x10", rc == 0 && optval == 0x10);
}

static void test_unsupported_level(int fd) {
    int rc, optval;
    socklen_t optlen;

    printf("[Unsupported level]\n");

    /* setsockopt with unknown level → ENOPROTOOPT */
    optval = 1;
    rc = setsockopt(fd, 0xFF, 0, &optval, sizeof(optval));
    check("setsockopt unsupported level → ENOPROTOOPT",
          rc == -1 && errno == ENOPROTOOPT);

    /* getsockopt with unknown level → EOPNOTSUPP on Linux */
    optval = 99; optlen = sizeof(optval);
    rc = getsockopt(fd, 0xFF, 0, &optval, &optlen);
    check("getsockopt unsupported level → EOPNOTSUPP",
          rc == -1 && errno == EOPNOTSUPP);
}

/* ---- UDP sendto → recvfrom loopback test ---- */

static void test_udp_loopback(void) {
    struct sockaddr_in addr;
    int sender, receiver, rc;
    socklen_t len;
    char send_buf[] = "hello_udp_loopback";
    char recv_buf[64];
    struct sockaddr_in from;

    printf("[UDP loopback]\n");

    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    addr.sin_port = htons(TEST_PORT + 10);

    /* Receiver: create, bind, then receive */
    receiver = socket(AF_INET, SOCK_DGRAM, 0);
    check("loopback receiver socket created", receiver >= 0);
    rc = bind(receiver, (struct sockaddr *)&addr, sizeof(addr));
    check("loopback receiver bind succeeds", rc == 0);

    /* Sender: create, send to receiver */
    sender = socket(AF_INET, SOCK_DGRAM, 0);
    check("loopback sender socket created", sender >= 0);
    rc = sendto(sender, send_buf, sizeof(send_buf), 0,
                (struct sockaddr *)&addr, sizeof(addr));
    check("loopback sendto succeeds", rc == sizeof(send_buf));

    /* Receiver: recvfrom (non-blocking would be ideal, but use blocking
       with a short timeout via SO_RCVTIMEO if available; here we just try
       once — on a working kernel this should return immediately) */
    memset(recv_buf, 0, sizeof(recv_buf));
    memset(&from, 0, sizeof(from));
    len = sizeof(from);
    rc = recvfrom(receiver, recv_buf, sizeof(recv_buf), 0,
                  (struct sockaddr *)&from, &len);
    check("loopback recvfrom returns data", rc == sizeof(send_buf));
    check("loopback data matches", rc > 0 && memcmp(recv_buf, send_buf, sizeof(send_buf)) == 0);
    check("loopback sender port correct",
          rc > 0 && len > 0 && ntohs(from.sin_port) != 0);

    close(sender);
    close(receiver);
}

/* ---- UDP bind/close/rebind lifecycle ---- */

static void test_udp_lifecycle(void) {
    struct sockaddr_in addr, bound_addr, remote, from;
    socklen_t len;
    int fd1, fd2, rc, optval;
    char send_buf[] = "lifecycle";
    char recv_buf[64];

    printf("[UDP lifecycle]\n");

    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    addr.sin_port = htons(TEST_PORT);

    memset(&remote, 0, sizeof(remote));
    remote.sin_family = AF_INET;
    remote.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    remote.sin_port = htons(TEST_PORT + 20);

    /* ---- Case 1: bind → close → rebind (must succeed) ---- */
    printf("  Case 1: bind → close → rebind\n");
    fd1 = socket(AF_INET, SOCK_DGRAM, 0);
    check("socket(fd1) created", fd1 >= 0);
    rc = bind(fd1, (struct sockaddr *)&addr, sizeof(addr));
    check("bind(fd1, port=5001) succeeds", rc == 0);
    close(fd1);
    fd2 = socket(AF_INET, SOCK_DGRAM, 0);
    check("socket(fd2) created", fd2 >= 0);
    rc = bind(fd2, (struct sockaddr *)&addr, sizeof(addr));
    check("bind(fd2, port=5001) after close succeeds", rc == 0);
    close(fd2);

    /* ---- Case 2: double bind without SO_REUSEADDR → EADDRINUSE ---- */
    printf("  Case 2: double bind without SO_REUSEADDR\n");
    fd1 = socket(AF_INET, SOCK_DGRAM, 0);
    fd2 = socket(AF_INET, SOCK_DGRAM, 0);
    rc = bind(fd1, (struct sockaddr *)&addr, sizeof(addr));
    check("bind(fd1) succeeds", rc == 0);
    rc = bind(fd2, (struct sockaddr *)&addr, sizeof(addr));
    check("bind(fd2) fails with EADDRINUSE", rc == -1 && errno == EADDRINUSE);
    close(fd1);
    close(fd2);

    /* ---- Case 3: double bind with SO_REUSEADDR → succeeds on Linux ----
     *
     * Linux since 3.19 allows two UDP sockets with SO_REUSEADDR to bind
     * the same address:port.  The second bind succeeds; both sockets
     * receive a copy of incoming packets (multicast-style for loopback).
     */
    printf("  Case 3: double bind with SO_REUSEADDR\n");
    fd1 = socket(AF_INET, SOCK_DGRAM, 0);
    fd2 = socket(AF_INET, SOCK_DGRAM, 0);
    optval = 1;
    setsockopt(fd1, SOL_SOCKET, SO_REUSEADDR, &optval, sizeof(optval));
    setsockopt(fd2, SOL_SOCKET, SO_REUSEADDR, &optval, sizeof(optval));
    rc = bind(fd1, (struct sockaddr *)&addr, sizeof(addr));
    check("bind(fd1) with REUSEADDR succeeds", rc == 0);
    rc = bind(fd2, (struct sockaddr *)&addr, sizeof(addr));
    check("bind(fd2) with REUSEADDR succeeds (same addr:port)",
          rc == 0);
    close(fd1);
    close(fd2);

    /* ---- Case 4: close old → new survives (same port, REUSEADDR) ---- */
    printf("  Case 4: close old socket, new socket survives\n");
    fd1 = socket(AF_INET, SOCK_DGRAM, 0);
    fd2 = socket(AF_INET, SOCK_DGRAM, 0);
    optval = 1;
    setsockopt(fd1, SOL_SOCKET, SO_REUSEADDR, &optval, sizeof(optval));
    setsockopt(fd2, SOL_SOCKET, SO_REUSEADDR, &optval, sizeof(optval));
    bind(fd1, (struct sockaddr *)&addr, sizeof(addr));
    bind(fd2, (struct sockaddr *)&addr, sizeof(addr));

    close(fd1); /* Close the OLD socket */

    /* fd2 must still work — sendto and recvfrom */
    rc = sendto(fd2, send_buf, sizeof(send_buf), 0,
                (struct sockaddr *)&remote, sizeof(remote));
    check("sendto(fd2) after closing fd1 succeeds", rc > 0);

    len = sizeof(bound_addr);
    rc = getsockname(fd2, (struct sockaddr *)&bound_addr, &len);
    check("getsockname(fd2) succeeds", rc == 0);
    check("fd2 port unchanged (5001)",
          rc == 0 && ntohs(bound_addr.sin_port) == TEST_PORT);

    close(fd2);

    /* ---- Case 5: close new → old survives (same port, REUSEADDR) ---- */
    printf("  Case 5: close new socket, old socket survives\n");
    fd1 = socket(AF_INET, SOCK_DGRAM, 0);
    fd2 = socket(AF_INET, SOCK_DGRAM, 0);
    optval = 1;
    setsockopt(fd1, SOL_SOCKET, SO_REUSEADDR, &optval, sizeof(optval));
    setsockopt(fd2, SOL_SOCKET, SO_REUSEADDR, &optval, sizeof(optval));
    bind(fd1, (struct sockaddr *)&addr, sizeof(addr));
    bind(fd2, (struct sockaddr *)&addr, sizeof(addr));

    close(fd2); /* Close the NEW socket */

    /* fd1 must still work */
    rc = sendto(fd1, send_buf, sizeof(send_buf), 0,
                (struct sockaddr *)&remote, sizeof(remote));
    check("sendto(fd1) after closing fd2 succeeds", rc > 0);

    len = sizeof(bound_addr);
    rc = getsockname(fd1, (struct sockaddr *)&bound_addr, &len);
    check("getsockname(fd1) succeeds", rc == 0);
    check("fd1 port unchanged (5001)",
          rc == 0 && ntohs(bound_addr.sin_port) == TEST_PORT);

    close(fd1);

    /* ---- Case 6: sendto → recvfrom on shared port (REUSEADDR) ---- */
    printf("  Case 6: sendto → recvfrom on shared port\n");
    fd1 = socket(AF_INET, SOCK_DGRAM, 0);
    fd2 = socket(AF_INET, SOCK_DGRAM, 0);
    optval = 1;
    setsockopt(fd1, SOL_SOCKET, SO_REUSEADDR, &optval, sizeof(optval));
    setsockopt(fd2, SOL_SOCKET, SO_REUSEADDR, &optval, sizeof(optval));
    bind(fd1, (struct sockaddr *)&addr, sizeof(addr));
    bind(fd2, (struct sockaddr *)&addr, sizeof(addr));

    /* Send from fd1 to the shared port */
    rc = sendto(fd1, send_buf, sizeof(send_buf), 0,
                (struct sockaddr *)&addr, sizeof(addr));
    check("sendto(shared port) succeeds", rc > 0);

    /* At least one of fd1/fd2 should receive the data */
    memset(recv_buf, 0, sizeof(recv_buf));
    memset(&from, 0, sizeof(from));
    len = sizeof(from);
    rc = recvfrom(fd1, recv_buf, sizeof(recv_buf), MSG_DONTWAIT,
                  (struct sockaddr *)&from, &len);
    if (rc <= 0) {
        /* fd1 didn't get it, try fd2 */
        len = sizeof(from);
        rc = recvfrom(fd2, recv_buf, sizeof(recv_buf), MSG_DONTWAIT,
                      (struct sockaddr *)&from, &len);
    }
    check("recvfrom on shared port returns data", rc > 0);
    if (rc > 0) {
        check("received data matches sent data",
              memcmp(recv_buf, send_buf, sizeof(send_buf)) == 0);
    }

    close(fd1);
    close(fd2);

    /* ---- Case 7: ephemeral port allocation ---- */
    printf("  Case 7: ephemeral port (port=0)\n");
    fd1 = socket(AF_INET, SOCK_DGRAM, 0);
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    addr.sin_port = htons(0);

    rc = bind(fd1, (struct sockaddr *)&addr, sizeof(addr));
    check("bind(port=0) succeeds", rc == 0);

    if (rc == 0) {
        len = sizeof(bound_addr);
        getsockname(fd1, (struct sockaddr *)&bound_addr, &len);
        check("ephemeral port is non-zero",
              ntohs(bound_addr.sin_port) != 0);
    }
    close(fd1);
}

int main(void) {
    int fd;

    printf("=== Socket option + UDP lifecycle guest test ===\n");
    printf("This test defines the kernel contract for iperf3 compatibility.\n\n");

    /* TCP socket */
    fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) {
        printf("FATAL: cannot create TCP socket\n");
        return 1;
    }
    test_sol_socket_options(fd, "TCP");
    test_tcp_level_options(fd);
    test_ip_level_options(fd, "TCP");
    test_unsupported_level(fd);
    close(fd);
    printf("\n");

    /* UDP socket */
    fd = socket(AF_INET, SOCK_DGRAM, 0);
    if (fd < 0) {
        printf("FATAL: cannot create UDP socket\n");
        return 1;
    }
    test_sol_socket_options(fd, "UDP");
    test_udp_level_options(fd);
    test_ip_level_options(fd, "UDP");
    test_unsupported_level(fd);
    close(fd);
    printf("\n");

    /* UDP loopback */
    test_udp_loopback();
    printf("\n");

    /* UDP lifecycle */
    test_udp_lifecycle();

    printf("\n=== Results: %d passed, %d failed ===\n", passes, failures);
    return failures > 0 ? 1 : 0;
}
