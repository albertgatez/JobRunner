// TcpListener: acepta clientes TCP locales y aplica la CidrAllowlist antes de
// entregar el fd (ADR-008/ADR-009, RF-20, RF-23, RNF-12/RNF-13).
#include <catch2/catch_test_macros.hpp>

#include <arpa/inet.h>
#include <sys/socket.h>
#include <unistd.h>

#include <chrono>
#include <string>
#include <thread>
#include <vector>

#include "io/reactor.hpp"
#include "network/cidr_allowlist.hpp"
#include "network/tcp_listener.hpp"
#include "support/watchdog.hpp"

using namespace jobrunner;
using jobrunner::testing::Watchdog;

namespace {

// Puerto fijo alto para pruebas locales; SO_REUSEADDR en TcpListener evita
// fallos por TIME_WAIT de una corrida anterior.
constexpr std::uint16_t kTestPort = 15987;

// Conecta un socket TCP de cliente a 127.0.0.1:port. Devuelve el fd (>=0) o
// -1 si la conexion fue rechazada por el peer antes de completarse.
int connect_client(std::uint16_t port) {
    int fd = ::socket(AF_INET, SOCK_STREAM, 0);
    REQUIRE(fd >= 0);
    sockaddr_in addr{};
    addr.sin_family = AF_INET;
    addr.sin_port = htons(port);
    ::inet_pton(AF_INET, "127.0.0.1", &addr.sin_addr);
    if (::connect(fd, reinterpret_cast<sockaddr*>(&addr), sizeof(addr)) != 0) {
        ::close(fd);
        return -1;
    }
    return fd;
}

// Da oportunidad al Reactor de procesar el accept() pendiente.
void pump(Reactor& reactor) {
    for (int i = 0; i < 20; ++i) {
        reactor.poll_once(10);
    }
}

}  // namespace

TEST_CASE("una IP en la allowlist es aceptada y recibe el callback on_accept") {
    Watchdog watchdog(10);
    Reactor reactor;

    bool accepted = false;
    std::string accepted_origin;
    bool rejected = false;

    CidrAllowlist allowlist;
    allowlist.add("127.0.0.1");

    TcpListener listener(
        reactor, "127.0.0.1", kTestPort,
        [&](int client_fd, std::string origin) {
            accepted = true;
            accepted_origin = std::move(origin);
            ::close(client_fd);
        },
        std::move(allowlist), [&](std::string) { rejected = true; });

    int client_fd = connect_client(kTestPort);
    REQUIRE(client_fd >= 0);

    pump(reactor);

    REQUIRE(accepted);
    REQUIRE_FALSE(rejected);
    REQUIRE(accepted_origin.starts_with("tcp:127.0.0.1:"));

    ::close(client_fd);
}

TEST_CASE("una allowlist vacia rechaza toda conexion remota (valor por defecto seguro)") {
    Watchdog watchdog(10);
    Reactor reactor;

    bool accepted = false;
    bool rejected = false;
    std::string rejected_origin;

    TcpListener listener(
        reactor, "127.0.0.1", kTestPort,
        [&](int client_fd, std::string) {
            accepted = true;
            ::close(client_fd);
        },
        CidrAllowlist{}, [&](std::string origin) {
            rejected = true;
            rejected_origin = std::move(origin);
        });

    int client_fd = connect_client(kTestPort);
    REQUIRE(client_fd >= 0);

    pump(reactor);

    REQUIRE_FALSE(accepted);
    REQUIRE(rejected);
    REQUIRE(rejected_origin.starts_with("tcp:127.0.0.1:"));

    // El servidor cerro el fd sin leer nada: una lectura del cliente debe
    // ver EOF (0) en vez de quedarse bloqueada.
    char buf[8];
    ssize_t n = ::recv(client_fd, buf, sizeof(buf), 0);
    REQUIRE(n == 0);

    ::close(client_fd);
}

TEST_CASE("stop_accepting() deja de aceptar nuevas conexiones TCP") {
    Watchdog watchdog(10);
    Reactor reactor;

    CidrAllowlist allowlist;
    allowlist.add("127.0.0.1");

    TcpListener listener(reactor, "127.0.0.1", kTestPort, [&](int client_fd, std::string) {
        ::close(client_fd);
    }, std::move(allowlist));

    listener.stop_accepting();

    int fd = ::socket(AF_INET, SOCK_STREAM, 0);
    REQUIRE(fd >= 0);
    sockaddr_in addr{};
    addr.sin_family = AF_INET;
    addr.sin_port = htons(kTestPort);
    ::inet_pton(AF_INET, "127.0.0.1", &addr.sin_addr);
    int rc = ::connect(fd, reinterpret_cast<sockaddr*>(&addr), sizeof(addr));
    // Sin listener escuchando en ese puerto, connect() falla (ECONNREFUSED).
    REQUIRE(rc != 0);
    ::close(fd);
}
