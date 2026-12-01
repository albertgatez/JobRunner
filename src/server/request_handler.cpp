#include "./request_handler.hpp"

#include <nlohmann/json.hpp>

#include <chrono>
#include <cstdio>
#include <ctime>

namespace jobrunner {

using json = nlohmann::json;

namespace {

// Version de protocolo soportada (ADR-008, RNF-32). Todo mensaje de
// request/response declara este campo; un cliente con una version distinta
// recibe un rechazo explicito en vez de un error de parseo generico.
constexpr int kProtocolVersion = 1;

// Agrega el campo "version" a toda respuesta antes de serializarla, para que
// request y response compartan el mismo envelope versionado.
// resp: objeto de respuesta ya armado (ok/error/job/jobs/etc.).
std::string finalize(json resp) {
    resp["version"] = kProtocolVersion;
    return resp.dump();
}

// Formatea un instante como ISO 8601 en UTC con milisegundos
// (p. ej. "2026-10-02T18:30:05.123Z"). El formato es ordenable como texto (RF-07).
std::string to_iso8601(TimePoint tp) {
    using namespace std::chrono;
    const auto ms = duration_cast<milliseconds>(tp.time_since_epoch()) % 1000;
    const std::time_t secs = Clock::to_time_t(tp);
    std::tm tm{};
    gmtime_r(&secs, &tm);
    char buf[32];
    std::strftime(buf, sizeof(buf), "%Y-%m-%dT%H:%M:%S", &tm);
    char out[48];
    std::snprintf(out, sizeof(out), "%s.%03dZ", buf, static_cast<int>(ms.count()));
    return out;
}
 
// Convierte un Job de dominio a JSON de respuesta.
// job: entidad de dominio a serializar.
json job_to_json(const Job& job) {
    json j;
    j["id"] = job.id;
    j["command"] = job.command;
    j["args"] = job.args;
    j["state"] = to_string(job.state);
    if (job.exit_code) j["exit_code"] = *job.exit_code;
    if (job.exit_signal) j["exit_signal"] = *job.exit_signal;
    j["received_at"] = to_iso8601(job.received_at);
    if (job.started_at) j["started_at"] = to_iso8601(*job.started_at);
    if (job.finished_at) j["finished_at"] = to_iso8601(*job.finished_at);
    j["stdout"] = job.stdout_data;
    j["stderr"] = job.stderr_data;
    if (!job.diagnostic.empty()) j["diagnostic"] = job.diagnostic;
    return j;
}

// Construye respuesta de error estandar.
// message: descripcion del error.
std::string error_response(const std::string& message) {
    json j;
    j["ok"] = false;
    j["error"] = message;
    return finalize(j);
}

}  // namespace

// Crea handler de protocolo.
// manager: orquestador del dominio.
RequestHandler::RequestHandler(JobManager& manager, Logger& logger)
    : manager_(manager), logger_(logger) {}

// Procesa request JSON y devuelve respuesta JSON.
// request_json: payload de entrada.
// client_origin: identidad del cliente para dedup.
std::string RequestHandler::handle(const std::string& request_json,
                                    const std::string& client_origin) {
    json request;
    try {
        request = json::parse(request_json);
    } catch (const std::exception& e) {
        return error_response(std::string("json invalido: ") + e.what());
    }

    // ADR-008 (RNF-32): la version se valida antes de interpretar el resto
    // del mensaje. Ausente o distinta a la soportada -> rechazo explicito,
    // sin intentar ejecutar ninguna operacion.
    if (!request.contains("version") || !request["version"].is_number_integer() ||
        request["version"].get<int>() != kProtocolVersion) {
        logger_.info("solicitud rechazada: version de protocolo no soportada (cliente: " +
                     client_origin + ")");
        return error_response("version de protocolo no soportada (se espera " +
                               std::to_string(kProtocolVersion) + ")");
    }

    try {
        if (!request.contains("op") || !request["op"].is_string()) {
            return error_response("falta el campo 'op'");
        }
        std::string op = request["op"];

        if (op == "submit") {
            if (!request.contains("command") || !request["command"].is_string()) {
                return error_response("falta 'command'");
            }
            std::string command = request["command"];
            std::vector<std::string> args;
            if (request.contains("args")) {
                for (const auto& a : request["args"]) args.push_back(a.get<std::string>());
            }
            auto result = manager_.submit(command, args, client_origin);
            json resp;
            resp["ok"] = result.accepted;
            if (!result.accepted) {
                resp["error"] = result.error_message;
            } else {
                resp["job_id"] = result.job_id;
                resp["was_duplicate"] = result.was_duplicate;
            }
            return finalize(resp);
        }

        if (op == "status") {
            if (!request.contains("id")) return error_response("falta 'id'");
            JobId id = request["id"].get<JobId>();
            auto job = manager_.status(id);
            json resp;
            resp["ok"] = job.has_value();
            if (job) {
                resp["job"] = job_to_json(*job);
            } else {
                resp["error"] = "job desconocido";
            }
            return finalize(resp);
        }

        if (op == "list") {
            std::optional<JobState> filter;
            if (request.contains("state") && request["state"].is_string()) {
                filter = parse_job_state(request["state"].get<std::string>());
                if (!filter) {
                    return error_response("estado desconocido: " +
                                           request["state"].get<std::string>());
                }
            }
            auto jobs = manager_.list(filter);
            json resp;
            resp["ok"] = true;
            json arr = json::array();
            for (const auto& j : jobs) arr.push_back(job_to_json(j));
            resp["jobs"] = arr;
            return finalize(resp);
        }

        if (op == "health") {
            // RF-24: resumen de salud del servicio, sin requerir ningun
            // campo adicional en la solicitud.
            auto h = manager_.health();
            json resp;
            resp["ok"] = true;
            resp["status"] = "running";
            resp["running"] = h.running;
            resp["queued"] = h.queued;
            resp["recent_failures"] = h.recent_failures;
            return finalize(resp);
        }

        if (op == "cancel") {
            if (!request.contains("id")) return error_response("falta 'id'");
            JobId id = request["id"].get<JobId>();
            bool found = manager_.cancel(id);
            json resp;
            resp["ok"] = found;
            if (!found) resp["error"] = "job desconocido";
            return finalize(resp);
        }

        return error_response("operacion desconocida: " + op);
    } catch (const std::exception& e) {
        return error_response(std::string("solicitud invalida: ") + e.what());
    }
}

}  // namespace jobrunner