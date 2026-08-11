/*
 * socket_options_test.c — Linux reference for iperf socket-option contract
 *
 * Compile (Linux):  gcc -o socket_options_test socket_options_test.c
 * Compile (macOS):  gcc -o socket_options_test socket_options_test.c
 * Run:              ./socket_options_test
 *
 * Uses raw numeric constants for level/optname so that the output matches
 * exactly what our kernel's syscall dispatch receives, not what a host libc
 * redefines them to.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <unistd.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <arpa/inet.h>

/* Numeric constants matching the Linux kernel ABI (== what our kernel sees).
   We use these instead of linux headers or host netinet headers so the
   reference transcript is portable and directly comparable. */
#define MY_SOL_SOCKET       1
#define MY_IPPROTO_IP       0
#define MY_IPPROTO_TCP      6
#define MY_IPPROTO_UDP     17

#define MY_SO_REUSEADDR     2
#define MY_SO_ERROR         4
#define MY_SO_SNDBUF        7
#define MY_SO_RCVBUF        8

#define MY_TCP_NODELAY      1
#define MY_TCP_WINDOW_CLAMP 10
#define MY_TCP_CONGESTION   13

#define MY_UDP_CORK         1
#define MY_IP_TOS           1

#define TEST_PORT 5001

static void indent(void) { printf("  "); }

/* ---- Socket option tests ---- */

static void test_sol_options(int fd, const char *label) {
    int rc, optval;
    socklen_t optlen;

    printf("--- SOL-level options on %s fd=%d ---\n", label, fd);

    /* SO_REUSEADDR set + get */
    optval = 1;
    rc = setsockopt(fd, MY_SOL_SOCKET, MY_SO_REUSEADDR, &optval, sizeof(optval));
    indent(); printf("setsockopt(SOL_SOCKET=%d, SO_REUSEADDR=%d, 1) = %d",
                     MY_SOL_SOCKET, MY_SO_REUSEADDR, rc);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");

    optval = 99; optlen = sizeof(optval);
    rc = getsockopt(fd, MY_SOL_SOCKET, MY_SO_REUSEADDR, &optval, &optlen);
    indent(); printf("getsockopt(SOL_SOCKET=%d, SO_REUSEADDR=%d) = %d  val=%d  len=%u",
                     MY_SOL_SOCKET, MY_SO_REUSEADDR, rc, optval, optlen);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");

    /* SO_SNDBUF set + get */
    optval = 131071;
    rc = setsockopt(fd, MY_SOL_SOCKET, MY_SO_SNDBUF, &optval, sizeof(optval));
    indent(); printf("setsockopt(SOL_SOCKET=%d, SO_SNDBUF=%d, %d) = %d",
                     MY_SOL_SOCKET, MY_SO_SNDBUF, optval, rc);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");

    optval = 99; optlen = sizeof(optval);
    rc = getsockopt(fd, MY_SOL_SOCKET, MY_SO_SNDBUF, &optval, &optlen);
    indent(); printf("getsockopt(SOL_SOCKET=%d, SO_SNDBUF=%d) = %d  val=%d  len=%u",
                     MY_SOL_SOCKET, MY_SO_SNDBUF, rc, optval, optlen);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");

    /* SO_RCVBUF set + get */
    optval = 131071;
    rc = setsockopt(fd, MY_SOL_SOCKET, MY_SO_RCVBUF, &optval, sizeof(optval));
    indent(); printf("setsockopt(SOL_SOCKET=%d, SO_RCVBUF=%d, %d) = %d",
                     MY_SOL_SOCKET, MY_SO_RCVBUF, optval, rc);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");

    optval = 99; optlen = sizeof(optval);
    rc = getsockopt(fd, MY_SOL_SOCKET, MY_SO_RCVBUF, &optval, &optlen);
    indent(); printf("getsockopt(SOL_SOCKET=%d, SO_RCVBUF=%d) = %d  val=%d  len=%u",
                     MY_SOL_SOCKET, MY_SO_RCVBUF, rc, optval, optlen);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");

    /* SO_ERROR get */
    optval = 99; optlen = sizeof(optval);
    rc = getsockopt(fd, MY_SOL_SOCKET, MY_SO_ERROR, &optval, &optlen);
    indent(); printf("getsockopt(SOL_SOCKET=%d, SO_ERROR=%d) = %d  val=%d  len=%u",
                     MY_SOL_SOCKET, MY_SO_ERROR, rc, optval, optlen);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");

    /* Unsupported SOL option (expect ENOPROTOOPT on Linux) */
    optval = 1; optlen = sizeof(optval);
    rc = getsockopt(fd, MY_SOL_SOCKET, 0xFFFF, &optval, &optlen);
    indent(); printf("getsockopt(SOL_SOCKET=%d, optname=0xFFFF) = %d",
                     MY_SOL_SOCKET, rc);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");
}

static void test_tcp_options(int fd) {
    int rc, optval;
    socklen_t optlen;

    printf("--- TCP-level options (fd=%d) ---\n", fd);

    /* TCP_NODELAY set + get */
    optval = 1;
    rc = setsockopt(fd, MY_IPPROTO_TCP, MY_TCP_NODELAY, &optval, sizeof(optval));
    indent(); printf("setsockopt(IPPROTO_TCP=%d, TCP_NODELAY=%d, 1) = %d",
                     MY_IPPROTO_TCP, MY_TCP_NODELAY, rc);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");

    optval = 99; optlen = sizeof(optval);
    rc = getsockopt(fd, MY_IPPROTO_TCP, MY_TCP_NODELAY, &optval, &optlen);
    indent(); printf("getsockopt(IPPROTO_TCP=%d, TCP_NODELAY=%d) = %d  val=%d  len=%u",
                     MY_IPPROTO_TCP, MY_TCP_NODELAY, rc, optval, optlen);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");

    /* TCP_WINDOW_CLAMP set + get */
    optval = 65535;
    rc = setsockopt(fd, MY_IPPROTO_TCP, MY_TCP_WINDOW_CLAMP, &optval, sizeof(optval));
    indent(); printf("setsockopt(IPPROTO_TCP=%d, TCP_WINDOW_CLAMP=%d, %d) = %d",
                     MY_IPPROTO_TCP, MY_TCP_WINDOW_CLAMP, optval, rc);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");

    optval = 99; optlen = sizeof(optval);
    rc = getsockopt(fd, MY_IPPROTO_TCP, MY_TCP_WINDOW_CLAMP, &optval, &optlen);
    indent(); printf("getsockopt(IPPROTO_TCP=%d, TCP_WINDOW_CLAMP=%d) = %d  val=%d  len=%u",
                     MY_IPPROTO_TCP, MY_TCP_WINDOW_CLAMP, rc, optval, optlen);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");

    /* TCP_CONGESTION set (string option — ENOPROTOOPT on vanilla kernel) */
    char cong[16] = "cubic";
    rc = setsockopt(fd, MY_IPPROTO_TCP, MY_TCP_CONGESTION, cong, strlen(cong));
    indent(); printf("setsockopt(IPPROTO_TCP=%d, TCP_CONGESTION=%d, \"cubic\") = %d",
                     MY_IPPROTO_TCP, MY_TCP_CONGESTION, rc);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");

    /* Unsupported TCP option */
    optval = 1; optlen = sizeof(optval);
    rc = getsockopt(fd, MY_IPPROTO_TCP, 0xFF, &optval, &optlen);
    indent(); printf("getsockopt(IPPROTO_TCP=%d, optname=0xFF) = %d",
                     MY_IPPROTO_TCP, rc);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");
}

static void test_udp_options(int fd) {
    int rc, optval;
    socklen_t optlen;

    printf("--- UDP-level options (fd=%d) ---\n", fd);

    /* UDP_CORK set + get */
    optval = 1;
    rc = setsockopt(fd, MY_IPPROTO_UDP, MY_UDP_CORK, &optval, sizeof(optval));
    indent(); printf("setsockopt(IPPROTO_UDP=%d, UDP_CORK=%d, 1) = %d",
                     MY_IPPROTO_UDP, MY_UDP_CORK, rc);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");

    optval = 99; optlen = sizeof(optval);
    rc = getsockopt(fd, MY_IPPROTO_UDP, MY_UDP_CORK, &optval, &optlen);
    indent(); printf("getsockopt(IPPROTO_UDP=%d, UDP_CORK=%d) = %d  val=%d  len=%u",
                     MY_IPPROTO_UDP, MY_UDP_CORK, rc, optval, optlen);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");
}

static void test_ip_options(int fd, const char *label) {
    int rc, optval;
    socklen_t optlen;

    printf("--- IP-level options on %s fd=%d ---\n", label, fd);

    /* IP_TOS set + get */
    optval = 0x10; /* IPTOS_LOWDELAY */
    rc = setsockopt(fd, MY_IPPROTO_IP, MY_IP_TOS, &optval, sizeof(optval));
    indent(); printf("setsockopt(IPPROTO_IP=%d, IP_TOS=%d, 0x%02x) = %d",
                     MY_IPPROTO_IP, MY_IP_TOS, optval, rc);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");

    optval = 99; optlen = sizeof(optval);
    rc = getsockopt(fd, MY_IPPROTO_IP, MY_IP_TOS, &optval, &optlen);
    indent(); printf("getsockopt(IPPROTO_IP=%d, IP_TOS=%d) = %d  val=0x%02x  len=%u",
                     MY_IPPROTO_IP, MY_IP_TOS, rc, optval, optlen);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");
}

static void test_bad_level(int fd) {
    int rc, optval;
    socklen_t optlen;

    printf("--- Unsupported level ---\n");

    optval = 1;
    rc = setsockopt(fd, 0xFF, 0, &optval, sizeof(optval));
    indent(); printf("setsockopt(level=0xFF, optname=0) = %d", rc);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");

    optval = 99; optlen = sizeof(optval);
    rc = getsockopt(fd, 0xFF, 0, &optval, &optlen);
    indent(); printf("getsockopt(level=0xFF, optname=0) = %d", rc);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");
}

/* ---- UDP bind/close/rebind lifecycle ---- */

static void test_udp_lifecycle(void) {
    struct sockaddr_in addr, bound_addr, remote;
    socklen_t len;
    int fd1, fd2, rc;
    int optval;
    char buf[] = "test";

    printf("=== UDP bind/close/rebind lifecycle ===\n\n");

    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    addr.sin_port = htons(TEST_PORT);

    memset(&remote, 0, sizeof(remote));
    remote.sin_family = AF_INET;
    remote.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    remote.sin_port = htons(12345);

    /* ---- Case 1: bind → close → rebind (should succeed) ---- */
    printf("--- Case 1: bind → close → rebind ---\n");
    fd1 = socket(AF_INET, SOCK_DGRAM, 0);
    rc = bind(fd1, (struct sockaddr *)&addr, sizeof(addr));
    indent(); printf("bind(fd1, port=%d) = %d", TEST_PORT, rc);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");

    close(fd1);
    indent(); printf("close(fd1)\n");

    fd2 = socket(AF_INET, SOCK_DGRAM, 0);
    rc = bind(fd2, (struct sockaddr *)&addr, sizeof(addr));
    indent(); printf("bind(fd2, port=%d) = %d", TEST_PORT, rc);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");
    close(fd2);
    printf("\n");

    /* ---- Case 2: two sockets, same port, no SO_REUSEADDR (EADDRINUSE) ---- */
    printf("--- Case 2: double bind without SO_REUSEADDR ---\n");
    fd1 = socket(AF_INET, SOCK_DGRAM, 0);
    fd2 = socket(AF_INET, SOCK_DGRAM, 0);
    rc = bind(fd1, (struct sockaddr *)&addr, sizeof(addr));
    indent(); printf("bind(fd1, port=%d) = %d", TEST_PORT, rc);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");

    rc = bind(fd2, (struct sockaddr *)&addr, sizeof(addr));
    indent(); printf("bind(fd2, port=%d) = %d  (expect EADDRINUSE)", TEST_PORT, rc);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");
    close(fd1);
    close(fd2);
    printf("\n");

    /* ---- Case 3: two sockets, same port, with SO_REUSEADDR ---- */
    printf("--- Case 3: double bind with SO_REUSEADDR ---\n");
    fd1 = socket(AF_INET, SOCK_DGRAM, 0);
    fd2 = socket(AF_INET, SOCK_DGRAM, 0);
    optval = 1;
    setsockopt(fd1, MY_SOL_SOCKET, MY_SO_REUSEADDR, &optval, sizeof(optval));
    setsockopt(fd2, MY_SOL_SOCKET, MY_SO_REUSEADDR, &optval, sizeof(optval));

    rc = bind(fd1, (struct sockaddr *)&addr, sizeof(addr));
    indent(); printf("bind(fd1, port=%d, REUSEADDR) = %d", TEST_PORT, rc);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");

    rc = bind(fd2, (struct sockaddr *)&addr, sizeof(addr));
    indent(); printf("bind(fd2, port=%d, REUSEADDR) = %d", TEST_PORT, rc);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");
    close(fd1);
    close(fd2);
    printf("\n");

    /* ---- Case 4: close old → new still works ---- */
    printf("--- Case 4: close old socket, new socket must survive ---\n");
    fd1 = socket(AF_INET, SOCK_DGRAM, 0);
    fd2 = socket(AF_INET, SOCK_DGRAM, 0);
    optval = 1;
    setsockopt(fd1, MY_SOL_SOCKET, MY_SO_REUSEADDR, &optval, sizeof(optval));
    setsockopt(fd2, MY_SOL_SOCKET, MY_SO_REUSEADDR, &optval, sizeof(optval));

    bind(fd1, (struct sockaddr *)&addr, sizeof(addr));
    bind(fd2, (struct sockaddr *)&addr, sizeof(addr));

    close(fd1);
    indent(); printf("close(fd1) — old socket\n");

    rc = sendto(fd2, buf, sizeof(buf), 0,
                (struct sockaddr *)&remote, sizeof(remote));
    indent(); printf("sendto(fd2) = %d  (must succeed)", rc);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");

    len = sizeof(bound_addr);
    rc = getsockname(fd2, (struct sockaddr *)&bound_addr, &len);
    indent(); printf("getsockname(fd2) = %d  port=%d",
                     rc, ntohs(bound_addr.sin_port));
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");

    close(fd2);
    printf("\n");

    /* ---- Case 5: close new → old still works ---- */
    printf("--- Case 5: close new socket, old socket must survive ---\n");
    fd1 = socket(AF_INET, SOCK_DGRAM, 0);
    fd2 = socket(AF_INET, SOCK_DGRAM, 0);
    optval = 1;
    setsockopt(fd1, MY_SOL_SOCKET, MY_SO_REUSEADDR, &optval, sizeof(optval));
    setsockopt(fd2, MY_SOL_SOCKET, MY_SO_REUSEADDR, &optval, sizeof(optval));

    bind(fd1, (struct sockaddr *)&addr, sizeof(addr));
    bind(fd2, (struct sockaddr *)&addr, sizeof(addr));

    close(fd2);
    indent(); printf("close(fd2) — new socket\n");

    rc = sendto(fd1, buf, sizeof(buf), 0,
                (struct sockaddr *)&remote, sizeof(remote));
    indent(); printf("sendto(fd1) = %d  (must succeed)", rc);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");

    len = sizeof(bound_addr);
    rc = getsockname(fd1, (struct sockaddr *)&bound_addr, &len);
    indent(); printf("getsockname(fd1) = %d  port=%d",
                     rc, ntohs(bound_addr.sin_port));
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");

    close(fd1);
    printf("\n");

    /* ---- Case 6: ephemeral port (port=0) ---- */
    printf("--- Case 6: ephemeral port allocation (port=0) ---\n");
    fd1 = socket(AF_INET, SOCK_DGRAM, 0);
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    addr.sin_port = htons(0);

    rc = bind(fd1, (struct sockaddr *)&addr, sizeof(addr));
    indent(); printf("bind(fd1, port=0) = %d", rc);
    if (rc < 0) printf("  errno=%d (%s)", errno, strerror(errno));
    printf("\n");

    if (rc == 0) {
        len = sizeof(bound_addr);
        getsockname(fd1, (struct sockaddr *)&bound_addr, &len);
        indent(); printf("actual bound port = %d\n", ntohs(bound_addr.sin_port));
    }
    close(fd1);
    printf("\n");
}

/* ---- Summary of expected kernel behavior ---- */

static void print_contract_summary(void) {
    printf("=== Expected kernel contract summary ===\n\n");
    printf("SOL_SOCKET (level=%d):\n", MY_SOL_SOCKET);
    printf("  setsockopt: SO_REUSEADDR=%d, SO_SNDBUF=%d, SO_RCVBUF=%d\n",
           MY_SO_REUSEADDR, MY_SO_SNDBUF, MY_SO_RCVBUF);
    printf("  getsockopt: SO_REUSEADDR=%d, SO_SNDBUF=%d, SO_RCVBUF=%d, SO_ERROR=%d\n",
           MY_SO_REUSEADDR, MY_SO_SNDBUF, MY_SO_RCVBUF, MY_SO_ERROR);
    printf("  unsupported optname → ENOPROTOOPT\n\n");

    printf("IPPROTO_TCP (level=%d):\n", MY_IPPROTO_TCP);
    printf("  setsockopt: TCP_NODELAY=%d, TCP_WINDOW_CLAMP=%d, TCP_CONGESTION=%d\n",
           MY_TCP_NODELAY, MY_TCP_WINDOW_CLAMP, MY_TCP_CONGESTION);
    printf("  getsockopt: TCP_NODELAY=%d\n", MY_TCP_NODELAY);
    printf("  unsupported optname → ENOPROTOOPT\n\n");

    printf("IPPROTO_UDP (level=%d):\n", MY_IPPROTO_UDP);
    printf("  setsockopt: UDP_CORK=%d\n", MY_UDP_CORK);
    printf("  getsockopt: UDP_CORK=%d\n", MY_UDP_CORK);
    printf("  unsupported optname → ENOPROTOOPT\n\n");

    printf("IPPROTO_IP (level=%d):\n", MY_IPPROTO_IP);
    printf("  setsockopt: IP_TOS=%d\n", MY_IP_TOS);
    printf("  getsockopt: IP_TOS=%d\n\n", MY_IP_TOS);

    printf("Unsupported level → ENOPROTOOPT\n\n");

    printf("UDP lifecycle:\n");
    printf("  bind → close → rebind (same port): must succeed\n");
    printf("  double bind without SO_REUSEADDR: must EADDRINUSE\n");
    printf("  double bind with SO_REUSEADDR: must succeed\n");
    printf("  close old + use new: new must survive\n");
    printf("  close new + use old: old must survive\n");
    printf("  bind port=0: must allocate ephemeral port\n\n");
}

int main(void) {
    int fd;

    printf("=== Socket option + UDP lifecycle reference ===\n\n");

    print_contract_summary();

    /* TCP socket options */
    fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) { perror("socket(tcp)"); return 1; }
    test_sol_options(fd, "TCP");
    test_tcp_options(fd);
    test_ip_options(fd, "TCP");
    test_bad_level(fd);
    close(fd);

    printf("\n");

    /* UDP socket options */
    fd = socket(AF_INET, SOCK_DGRAM, 0);
    if (fd < 0) { perror("socket(udp)"); return 1; }
    test_sol_options(fd, "UDP");
    test_udp_options(fd);
    test_ip_options(fd, "UDP");
    test_bad_level(fd);
    close(fd);

    printf("\n");

    /* UDP lifecycle */
    test_udp_lifecycle();

    printf("=== All tests complete ===\n");
    return 0;
}
