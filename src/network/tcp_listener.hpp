#pragma once

#include <cstdint>
#include <functional>
#include <string>

#include "../io/reactor.hpp"
#include "./cidr_allowlist.hpp"

namespace jobrunner {

/**
 * Listener para conexiones entrantes por TCP (acceso remoto, ADR-008/ADR-009).
 * Misma interfaz (AcceptCallback) que UnixSocketListener: Connection,
 * FrameCodec y RequestHandler no cambian, solo el transporte.
 */
class TcpListener {
   public:
    using AcceptCallback = std::function<void(int client_fd, std::string origin)>;
    // Se invoca cuando una conexion se rechaza por no estar en la allowlist
    // (ADR-009, RF-23), antes de leer ningun byte del cliente.
    using RejectCallback = std::function<void(std::string origin)>;

    /**
     * Construye y registra el listener TCP en el reactor.
     * @param reactor Loop de eventos.
     * @param bind_address Interfaz en la que escuchar (ej. "127.0.0.1" o "0.0.0.0").
     * @param port Puerto TCP.
     * @param on_accept Callback para cada cliente aceptado y permitido.
     * @param allowlist Redes/direcciones permitidas (ADR-009). Vacia = no se
     *        acepta ninguna conexion remota (valor por defecto seguro, RNF-12).
     * @param on_rejected Callback opcional para registrar intentos rechazados.
     */
    TcpListener(Reactor& reactor, std::string bind_address, std::uint16_t port,
                AcceptCallback on_accept, CidrAllowlist allowlist,
                RejectCallback on_rejected = {});

    /**
     * Libera recursos del listener.
     */
    ~TcpListener();

    TcpListener(const TcpListener&) = delete;
    TcpListener& operator=(const TcpListener&) = delete;

    /**
     * Detiene la aceptacion de nuevas conexiones.
     */
    void stop_accepting();

   private:
    /**
     * Acepta conexiones pendientes y notifica via callback.
     */
    void on_connection_ready();

    Reactor& reactor_;
    std::string bind_address_;
    std::uint16_t port_;
    AcceptCallback on_accept_;
    CidrAllowlist allowlist_;
    RejectCallback on_rejected_;
    int listen_fd_{-1};
};

}  // namespace jobrunner
