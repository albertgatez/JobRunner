// UnixSocketListener: los sockets que crea no se heredan a los Jobs (INC-03,
// RNF-16). Un descriptor sin FD_CLOEXEC sobrevive a execvp() y el Job puede
// leer o escribir en la conexion de otro cliente.
#include <catch2/catch_test_macros.hpp>

#include <fcntl.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>

#include <cstring>
#include <string>

#include "io/reactor.hpp"
#include "network/unix_socket_listener.hpp"
#include "support/watchdog.hpp"

using namespace jobrunner;
using jobrunner::testing::Watchdog;

namespace {

int connect_unix(const std::string& path) {
    int fd = ::socket(AF_UNIX, SOCK_STREAM, 0);
    REQUIRE(fd >= 0);
    sockaddr_un addr{};
    addr.sun_family = AF_UNIX;
    std::strncpy(addr.sun_path, path.c_str(), sizeof(addr.sun_path) - 1);
    REQUIRE(::connect(fd, reinterpret_cast<sockaddr*>(&addr), sizeof(addr)) == 0);
    return fd;
}

bool has_cloexec(int fd) { return (::fcntl(fd, F_GETFD) & FD_CLOEXEC) != 0; }

// Cuenta los sockets abiertos de este proceso que NO tienen FD_CLOEXEC.
int sockets_without_cloexec() {
    int count = 0;
    for (int fd = 0; fd < 1024; ++fd) {
        int flags = ::fcntl(fd, F_GETFD);
        if (flags < 0) continue;
        int type = 0;
        socklen_t len = sizeof(type);
        if (::getsockopt(fd, SOL_SOCKET, SO_TYPE, &type, &len) == 0 && !(flags & FD_CLOEXEC)) {
            ++count;
        }
    }
    return count;
}

}  // namespace

TEST_CASE("el socket de escucha y las conexiones aceptadas tienen FD_CLOEXEC (INC-03)",
          "[listener][INC-03][RNF-16]") {
    Watchdog watchdog(10);
    Reactor reactor;
    const std::string path = "/tmp/jobrunner-inc03-test.sock";

    const int before = sockets_without_cloexec();
    int accepted_fd = -1;
    UnixSocketListener listener(reactor, path, [&](int client_fd, std::string) {
        accepted_fd = client_fd;
    });
    // El socket de escucha recien creado no agrega sockets heredables.
    CHECK(sockets_without_cloexec() == before);

    int client = connect_unix(path);
    for (int i = 0; i < 20 && accepted_fd < 0; ++i) reactor.poll_once(10);
    REQUIRE(accepted_fd >= 0);
    CHECK(has_cloexec(accepted_fd));

    ::close(accepted_fd);
    ::close(client);
}
