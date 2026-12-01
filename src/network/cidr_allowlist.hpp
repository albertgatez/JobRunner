#pragma once

#include <arpa/inet.h>
#include <netinet/in.h>

#include <cstdint>
#include <stdexcept>
#include <string>
#include <vector>

namespace jobrunner {

/**
 * Lista de redes/direcciones IPv4 permitidas para acceso remoto (ADR-009,
 * RF-20, RNF-13). Valor por defecto seguro: sin entradas, no se permite
 * ninguna conexion ("nada permitido" en vez de "todo permitido").
 */
class CidrAllowlist {
   public:
    /**
     * Agrega una entrada a la lista ("a.b.c.d/n" o "a.b.c.d", que implica
     * /32). Lanza std::invalid_argument si el formato es invalido, para que
     * un typo en la configuracion se detecte al arrancar, no en silencio.
     * @param cidr Direccion o rango CIDR en notacion IPv4.
     */
    void add(const std::string& cidr) {
        std::string ip_part = cidr;
        int prefix = 32;

        auto slash = cidr.find('/');
        if (slash != std::string::npos) {
            ip_part = cidr.substr(0, slash);
            const std::string prefix_part = cidr.substr(slash + 1);
            try {
                prefix = std::stoi(prefix_part);
            } catch (const std::exception&) {
                throw std::invalid_argument("prefijo CIDR invalido en '" + cidr + "'");
            }
            if (prefix < 0 || prefix > 32) {
                throw std::invalid_argument("prefijo CIDR fuera de rango (0-32) en '" + cidr +
                                             "'");
            }
        }

        in_addr network{};
        if (::inet_pton(AF_INET, ip_part.c_str(), &network) != 1) {
            throw std::invalid_argument("direccion IPv4 invalida en '" + cidr + "'");
        }

        // Mascara en orden de red. prefix == 0 (0.0.0.0/0) coincide con
        // cualquier direccion: es CIDR valido, pero anula la restriccion;
        // el ADR-009 deja la responsabilidad de no usarlo mal en el equipo.
        std::uint32_t mask_host = (prefix == 0) ? 0u : (0xFFFFFFFFu << (32 - prefix));
        in_addr mask{};
        mask.s_addr = htonl(mask_host);

        entries_.push_back(Entry{network, mask});
    }

    /**
     * Indica si la lista no tiene ninguna entrada configurada.
     * @return true si esta vacia (ninguna conexion remota se permite).
     */
    bool empty() const { return entries_.empty(); }

    /**
     * Evalua si una direccion IPv4 esta cubierta por alguna entrada.
     * @param addr Direccion del cliente (orden de red, como la da getpeername()).
     * @return true si coincide con al menos una entrada permitida.
     */
    bool allows(in_addr addr) const {
        for (const auto& e : entries_) {
            if ((addr.s_addr & e.mask.s_addr) == (e.network.s_addr & e.mask.s_addr)) return true;
        }
        return false;
    }

   private:
    struct Entry {
        in_addr network;
        in_addr mask;
    };
    std::vector<Entry> entries_;
};

}  // namespace jobrunner
