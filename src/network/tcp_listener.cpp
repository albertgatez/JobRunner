#include "./tcp_listener.hpp"

#include <arpa/inet.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <sys/socket.h>
#include <unistd.h>

#include <cerrno>
#include <cstring>
#include <stdexcept>

namespace jobrunner {

namespace {
// Marca un fd como no bloqueante.
void set_nonblocking(int fd) {
    int flags = fcntl(fd, F_GETFL, 0);
    fcntl(fd, F_SETFL, flags | O_NONBLOCK);
}
}  // namespace

// Crea el socket TCP de escucha y lo registra en el reactor.
// reactor: loop de eventos.
// bind_address: interfaz donde escuchar (RNF-12: nunca 0.0.0.0 por defecto).
// port: puerto TCP.
// on_accept: callback al aceptar un cliente.
TcpListener::TcpListener(Reactor& reactor, std::string bind_address, std::uint16_t port,
                          AcceptCallback on_accept, CidrAllowlist allowlist,
                          RejectCallback on_rejected)
    : reactor_(reactor),
      bind_address_(std::move(bind_address)),
      port_(port),
      on_accept_(std::move(on_accept)),
      allowlist_(std::move(allowlist)),
      on_rejected_(std::move(on_rejected)) {
    // SOCK_CLOEXEC: los Jobs no deben heredar el socket de escucha (INC-03).
    listen_fd_ = ::socket(AF_INET, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (listen_fd_ < 0) throw std::runtime_error(std::string("socket: ") + std::strerror(errno));

    // Permite reiniciar el servidor sin esperar TIME_WAIT del puerto anterior.
    int opt = 1;
    ::setsockopt(listen_fd_, SOL_SOCKET, SO_REUSEADDR, &opt, sizeof(opt));

    sockaddr_in addr{};
    addr.sin_family = AF_INET;
    addr.sin_port = htons(port_);
    if (::inet_pton(AF_INET, bind_address_.c_str(), &addr.sin_addr) != 1) {
        ::close(listen_fd_);
        throw std::runtime_error("direccion de bind invalida: " + bind_address_);
    }

    if (::bind(listen_fd_, reinterpret_cast<sockaddr*>(&addr), sizeof(addr)) != 0) {
        std::string err = std::strerror(errno);
        ::close(listen_fd_);
        throw std::runtime_error("bind: " + err);
    }
    if (::listen(listen_fd_, /*backlog=*/64) != 0) {
        std::string err = std::strerror(errno);
        ::close(listen_fd_);
        throw std::runtime_error("listen: " + err);
    }
    set_nonblocking(listen_fd_);

    reactor_.add_read(listen_fd_, [this] { on_connection_ready(); });
}

// Cierra el listener TCP.
TcpListener::~TcpListener() {
    if (listen_fd_ >= 0) {
        reactor_.remove(listen_fd_);
        ::close(listen_fd_);
    }
}

// Acepta clientes pendientes y notifica callback con origen "tcp:<ip>:<puerto>".
void TcpListener::on_connection_ready() {
    while (true) {
        sockaddr_in peer{};
        socklen_t peer_len = sizeof(peer);
        // SOCK_CLOEXEC: evita que el fd del cliente sobreviva a execvp() en un
        // Job lanzado despues (mismo riesgo que INC-03, documentado para
        // UnixSocketListener; aqui se corrige desde el inicio).
        int client_fd = ::accept4(listen_fd_, reinterpret_cast<sockaddr*>(&peer), &peer_len,
                                   SOCK_NONBLOCK | SOCK_CLOEXEC);
        if (client_fd < 0) {
            if (errno == EAGAIN || errno == EWOULDBLOCK) break;
            if (errno == EINTR) continue;
            break;
        }

        char ip_buf[INET_ADDRSTRLEN] = {};
        ::inet_ntop(AF_INET, &peer.sin_addr, ip_buf, sizeof(ip_buf));
        std::string origin =
            "tcp:" + std::string(ip_buf) + ":" + std::to_string(ntohs(peer.sin_port));

        // ADR-009 (RF-20, RNF-12, RNF-13): se valida el origen ANTES de leer
        // ningun byte del cliente. Sin entradas en la allowlist, nada se
        // permite (valor por defecto seguro) — por eso esta comparacion va
        // primero, no al final.
        if (!allowlist_.allows(peer.sin_addr)) {
            ::close(client_fd);
            if (on_rejected_) on_rejected_(origin);
            continue;
        }

        // Evita el efecto Nagle: las respuestas son pequenas y no se
        // benefician de esperar a acumular mas bytes.
        int nodelay = 1;
        ::setsockopt(client_fd, IPPROTO_TCP, TCP_NODELAY, &nodelay, sizeof(nodelay));

        on_accept_(client_fd, origin);
    }
}

// Detiene aceptacion de nuevas conexiones.
void TcpListener::stop_accepting() {
    if (listen_fd_ >= 0) {
        reactor_.remove(listen_fd_);
        ::close(listen_fd_);
        listen_fd_ = -1;
    }
}

}  // namespace jobrunner
