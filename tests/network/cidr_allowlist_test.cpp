// CidrAllowlist: parseo y coincidencia de direcciones/rangos IPv4 (ADR-009,
// RF-20, RNF-13).
#include <catch2/catch_test_macros.hpp>

#include <arpa/inet.h>

#include "network/cidr_allowlist.hpp"

using namespace jobrunner;

namespace {
in_addr addr(const char* ip) {
    in_addr a{};
    REQUIRE(::inet_pton(AF_INET, ip, &a) == 1);
    return a;
}
}  // namespace

TEST_CASE("una allowlist vacia no permite ninguna direccion (valor por defecto seguro)") {
    CidrAllowlist allowlist;
    REQUIRE(allowlist.empty());
    REQUIRE_FALSE(allowlist.allows(addr("127.0.0.1")));
    REQUIRE_FALSE(allowlist.allows(addr("192.168.1.1")));
}

TEST_CASE("una direccion exacta (sin /) permite solo esa IP") {
    CidrAllowlist allowlist;
    allowlist.add("192.168.1.50");
    REQUIRE_FALSE(allowlist.empty());
    REQUIRE(allowlist.allows(addr("192.168.1.50")));
    REQUIRE_FALSE(allowlist.allows(addr("192.168.1.51")));
}

TEST_CASE("un rango CIDR permite cualquier direccion dentro del rango") {
    CidrAllowlist allowlist;
    allowlist.add("192.168.1.0/24");
    REQUIRE(allowlist.allows(addr("192.168.1.1")));
    REQUIRE(allowlist.allows(addr("192.168.1.254")));
    REQUIRE_FALSE(allowlist.allows(addr("192.168.2.1")));
}

TEST_CASE("multiples entradas se evaluan con OR") {
    CidrAllowlist allowlist;
    allowlist.add("10.0.0.5");
    allowlist.add("172.16.0.0/16");
    REQUIRE(allowlist.allows(addr("10.0.0.5")));
    REQUIRE(allowlist.allows(addr("172.16.5.9")));
    REQUIRE_FALSE(allowlist.allows(addr("10.0.0.6")));
    REQUIRE_FALSE(allowlist.allows(addr("8.8.8.8")));
}

TEST_CASE("/32 equivale a una direccion exacta") {
    CidrAllowlist allowlist;
    allowlist.add("203.0.113.9/32");
    REQUIRE(allowlist.allows(addr("203.0.113.9")));
    REQUIRE_FALSE(allowlist.allows(addr("203.0.113.10")));
}

TEST_CASE("/0 permite cualquier direccion (CIDR valido, aunque anula la restriccion)") {
    CidrAllowlist allowlist;
    allowlist.add("0.0.0.0/0");
    REQUIRE(allowlist.allows(addr("1.2.3.4")));
    REQUIRE(allowlist.allows(addr("255.255.255.255")));
}

TEST_CASE("una direccion IPv4 invalida lanza std::invalid_argument") {
    CidrAllowlist allowlist;
    REQUIRE_THROWS_AS(allowlist.add("no-es-una-ip"), std::invalid_argument);
    REQUIRE_THROWS_AS(allowlist.add("300.1.1.1"), std::invalid_argument);
}

TEST_CASE("un prefijo CIDR invalido o fuera de rango lanza std::invalid_argument") {
    CidrAllowlist allowlist;
    REQUIRE_THROWS_AS(allowlist.add("192.168.1.0/abc"), std::invalid_argument);
    REQUIRE_THROWS_AS(allowlist.add("192.168.1.0/33"), std::invalid_argument);
    REQUIRE_THROWS_AS(allowlist.add("192.168.1.0/-1"), std::invalid_argument);
}
