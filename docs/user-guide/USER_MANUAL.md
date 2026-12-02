# JobRunner (J.U.A.N.) — User Manual

**Job Utility for Administration of Nodes**

A Linux-based background job execution and management system. Submit OS commands as background jobs, monitor their status, retrieve their output, and cancel them — locally or from another machine on your LAN/VPN — through a simple CLI.

---

## Table of Contents

1. [Overview](#overview)
2. [Installation](#installation)
3. [Quick Start](#quick-start)
4. [Server Options](#server-options)
5. [Remote Access (LAN/VPN)](#remote-access-lanvpn)
6. [Commands](#commands)
7. [Job States](#job-states)
8. [Output Format](#output-format)
9. [Exit Codes](#exit-codes)
10. [Logs](#logs)
11. [Architecture Overview](#architecture-overview)
12. [Running the Tests](#running-the-tests)
13. [Troubleshooting](#troubleshooting)
14. [Limitations](#limitations)

---

## Overview

JobRunner consists of two programs:

| Program | Purpose |
|---------|---------|
| `jobrunner-server` | Background daemon that receives, runs, and manages jobs |
| `jobrunner-cli` | Command-line client to interact with the server |

The server always listens on a **Unix domain socket** (default: `/tmp/jobrunner.sock`) for local clients. Optionally, it also listens on a **TCP port** for remote clients on a private network (LAN or VPN). The client sends JSON requests and prints the JSON response to stdout.

---

## Installation

### Prerequisites

- Linux (tested on Ubuntu, including WSL2)
- C++20-compatible compiler (`g++` or `clang++`)
- CMake 3.14 or newer
- SQLite 3 development headers (Fedora: `sudo dnf install sqlite-devel`, Debian/Ubuntu: `sudo apt install libsqlite3-dev`)
- Internet access on the first build: CMake downloads Catch2 and nlohmann/json, and the SQLite amalgamation if the headers are missing

No root privileges are needed to build or run JobRunner.

### Build

From the repository root:

```bash
cmake -S . -B build
cmake --build build -j
```

This produces three programs in `build/`:

| File | Purpose |
|------|---------|
| `build/jobrunner-server` | The server |
| `build/jobrunner-cli` | The client |
| `build/jobrunner_tests` | The automated tests |

Rebuild after any change in `src/`.

---

## Quick Start

Open two terminal windows in the repository root.

**Terminal 1 — Start the server:**

```bash
./build/jobrunner-server
```

The server writes its log to stderr and runs in the foreground. Press `Ctrl+C` to shut it down gracefully.

**Terminal 2 — Send commands:**

```bash
./build/jobrunner-cli /tmp/jobrunner.sock submit echo "Hello from JobRunner"
./build/jobrunner-cli /tmp/jobrunner.sock status 1
./build/jobrunner-cli /tmp/jobrunner.sock list
./build/jobrunner-cli /tmp/jobrunner.sock list SUCCEEDED
./build/jobrunner-cli /tmp/jobrunner.sock submit sleep 30
./build/jobrunner-cli /tmp/jobrunner.sock cancel 2
./build/jobrunner-cli /tmp/jobrunner.sock health
```

Run `./build/jobrunner-cli` with no arguments, or `./build/jobrunner-server --help`, to see the usage.

---

## Server Options

```bash
./build/jobrunner-server [socket] [max_concurrent] [options]
```

| Argument | Default | Description |
|---|---|---|
| `socket` | `/tmp/jobrunner.sock` | Unix socket path |
| `max_concurrent` | `3` | Jobs running at the same time; the rest wait in a FIFO queue (capacity 10) |
| `--data-dir DIR` | `./data` | Data directory. Job history is stored in `DIR/jobrunner.db` (SQLite) |
| `--reset-db` | off | Deletes **all** job records before starting; job ids restart at 1 |
| `--tcp-port PORT` | off | Enables remote access over TCP on this port |
| `--tcp-bind IP` | `127.0.0.1` | Interface for the TCP port. Use the machine's LAN/VPN address for remote access |
| `--allow-network CIDR` | none | IPv4 address or range allowed to connect over TCP (e.g. `192.168.1.50` or `192.168.1.0/24`). Repeat it to allow several. With none, **no** remote client is accepted |
| `-h`, `--help` | | Shows usage |

Only one server can use a given data directory at a time; a second one exits with `otra instancia de JobRunner ya usa .../jobrunner.db`.

### Persistence and restarts

Job history (command, arguments, state, timestamps, exit code, stdout/stderr) is kept in SQLite and survives restarts.

- **Controlled shutdown** (`Ctrl+C` or `kill <pid>`): the server stops accepting work. Jobs in `RUNNING` are canceled (`CANCELED`, with `finished_at` and `"diagnostic": "cancelado por cierre del servicio"`). Jobs that ignore `SIGTERM` for 5 s get `SIGKILL`. Jobs still in `QUEUED` stay queued and start when the server comes back.
- **Abrupt termination** (`kill -9`, crash): the kernel kills each job's main process together with the server. On the next start, jobs that were `RUNNING` become `FAILED` with `"diagnostic": "interrumpido por reinicio del servicio"`, and any leftover process of theirs is terminated after checking it is really the same process. `QUEUED` jobs are queued again in arrival order.

---

## Remote Access (LAN/VPN)

Remote access is **off by default**. To enable it, give the server a TCP port, the interface to listen on, and the networks allowed to connect.

**On the server machine** (for example, LAN address `192.168.1.10`):

```bash
./build/jobrunner-server /tmp/jobrunner.sock 3 \
  --tcp-port 9000 --tcp-bind 192.168.1.10 --allow-network 192.168.1.0/24
```

**On a client machine in the same LAN/VPN**, use `host:port` instead of the socket path:

```bash
./build/jobrunner-cli 192.168.1.10:9000 submit echo hola
./build/jobrunner-cli 192.168.1.10:9000 list
```

Remote commands behave exactly like local ones: same requests, same responses, same jobs. A local client and a remote client see each other's jobs.

Security rules:

- Never bind to `0.0.0.0` or to a public interface. JobRunner is meant for a trusted LAN or VPN only, never for the public Internet.
- A connection from an address outside `--allow-network` is closed before any data is read, and the attempt is logged with its origin (`conexion TCP rechazada (fuera de la allowlist): tcp:<ip>:<port>`).
- Traffic is **not encrypted** and clients are **not authenticated**; access is controlled by network origin only. Use a VPN if the network itself is not trusted. See `docs/modelo-de-amenazas.md`.
- A firewall rule that only opens the port to the same network is recommended as an extra layer.

---

## Commands

All commands take an `<endpoint>` first: a Unix socket path (local) or `host:port` (remote).

### `submit` — Run a command as a background job

```bash
./build/jobrunner-cli <endpoint> submit <command> [args...]
```

| Parameter | Required | Description |
|-----------|----------|-------------|
| `command` | Yes | The executable to run (e.g., `ls`, `python3`, `sleep`) |
| `args` | No | Arguments to pass to the command |

**Examples:**

```bash
./build/jobrunner-cli <endpoint> submit ls -la /tmp
./build/jobrunner-cli <endpoint> submit python3 -c "print(42)"
./build/jobrunner-cli <endpoint> submit sleep 30
```

**Response:**

```json
{"job_id": 1, "ok": true, "version": 1, "was_duplicate": false}
```

**Notes:**

- Empty commands are rejected: `"el comando no puede estar vacio"`.
- The command is run directly (no shell). To use pipes or redirections, submit `sh -c "..."`.
- A command that does not exist is accepted and ends as `FAILED` with `exit_code` 127.
- If the same client submits the identical command with identical arguments within **3 seconds**, the server returns the original job id with `"was_duplicate": true` instead of creating a new job.
- Up to `max_concurrent` jobs run at once; additional jobs wait in a FIFO queue of 10. When the queue is full the request is rejected: `"cola llena (10 jobs en espera), intenta mas tarde"`.

---

### `status` — Check a specific job

```bash
./build/jobrunner-cli <endpoint> status <id>
```

**Example response:**

```json
{
  "job": {
    "args": ["hola"],
    "command": "echo",
    "exit_code": 0,
    "finished_at": "2026-12-02T01:04:48.216Z",
    "id": 1,
    "received_at": "2026-12-02T01:04:48.212Z",
    "started_at": "2026-12-02T01:04:48.214Z",
    "state": "SUCCEEDED",
    "stderr": "",
    "stdout": "hola\n"
  },
  "ok": true,
  "version": 1
}
```

An unknown id returns `{"error": "job desconocido", "ok": false, "version": 1}`.

---

### `list` — List all jobs (with optional filter)

```bash
./build/jobrunner-cli <endpoint> list [state]
```

| Parameter | Required | Description |
|-----------|----------|-------------|
| `state` | No | Filter by state: `QUEUED`, `RUNNING`, `SUCCEEDED`, `FAILED`, or `CANCELED` |

The response contains `"jobs"`: an array with the **full job object** of each job (same fields as `status`, including stdout and stderr). An unknown state returns `"estado desconocido: <state>"`.

With many jobs that produce large output, the `list` response can exceed the 1 MiB message limit; filter by state or use `status` for those jobs.

---

### `cancel` — Cancel a queued or running job

```bash
./build/jobrunner-cli <endpoint> cancel <id>
```

| Current State | Result |
|---------------|--------|
| `QUEUED` | Marked as `CANCELED` immediately (never starts) |
| `RUNNING` | Marked as `CANCELED` immediately; `SIGTERM` is sent to the job's process group, and `SIGKILL` follows after 5 s if the main process is still running |
| `SUCCEEDED` / `FAILED` / `CANCELED` | No change — returns `"ok": true` |

Canceling is **idempotent**: canceling a finished job, or canceling twice, always returns `"ok": true` without changing the job.

---

### `health` — Service summary

```bash
./build/jobrunner-cli <endpoint> health
```

```json
{"ok": true, "queued": 0, "recent_failures": 0, "running": 0, "status": "running", "version": 1}
```

| Field | Meaning |
|-------|---------|
| `status` | `"running"` while the service is up |
| `running` | Jobs currently running |
| `queued` | Jobs waiting in the queue |
| `recent_failures` | Jobs that recently ended as `FAILED` (including launch failures) |

---

## Job States

```
  submit
    │
    ▼
 ┌────────┐   cancel    ┌──────────┐
 │ QUEUED │ ──────────▶ │ CANCELED │
 └────────┘             └──────────┘
    │ start (or launch failure ─▶ FAILED)
    ▼
 ┌────────┐
 │RUNNING │
 └────────┘
    ├── exit code 0 ──────▶ SUCCEEDED
    ├── exit code ≠ 0 ────▶ FAILED
    ├── killed by signal ─▶ FAILED
    └── cancel ───────────▶ CANCELED
```

| State | Meaning |
|-------|---------|
| `QUEUED` | Accepted by the server, waiting for a free slot |
| `RUNNING` | Child process is currently executing |
| `SUCCEEDED` | Process exited normally with exit code 0 |
| `FAILED` | Process exited with a non-zero code, was killed by a signal, could not be started, or was interrupted by a server crash |
| `CANCELED` | Canceled by the user, or by a controlled server shutdown |

Terminal states (`SUCCEEDED`, `FAILED`, `CANCELED`) are final and cannot change.

---

## Output Format

All messages are JSON. Every response contains `"ok"` and the protocol `"version"` (currently `1`):

```json
{"ok": true, "version": 1, ...}
{"ok": false, "error": "human-readable error message", "version": 1}
```

### Job Object Fields

Fields that do not apply are **omitted** (a client should treat a missing field as `null`).

| Field | Type | Description |
|-------|------|-------------|
| `id` | integer | Unique job identifier |
| `command` | string | Executable that was run |
| `args` | array of strings | Arguments passed to the command |
| `state` | string | Current state (see [Job States](#job-states)) |
| `exit_code` | integer | Exit code, only if the process exited normally |
| `exit_signal` | integer | Signal number, only if a signal terminated the process (not populated when the job was already `CANCELED`) |
| `diagnostic` | string | Explains a launch failure, recovery after a restart, or cancellation during shutdown |
| `stdout` | string | Captured standard output |
| `stderr` | string | Captured standard error |
| `received_at` | string (ISO 8601, UTC) | When the job was accepted |
| `started_at` | string (ISO 8601, UTC) | When the process was started |
| `finished_at` | string (ISO 8601, UTC) | When the job reached a terminal state |

---

## Exit Codes

The CLI process exits with:

| Code | Meaning |
|------|---------|
| `0` | The server returned `"ok": true` |
| `1` | The server returned `"ok": false`, or the server could not be reached |

---

## Logs

The server log goes to stderr. Redirect it to keep it: `./build/jobrunner-server 2> jobrunner.log`.

Each line has a local timestamp, a level, and — for job events — the job id:

```
2026-12-01T19:04:48 [INFO] job=1 job recibido: echo
2026-12-01T19:04:48 [INFO] job=1 job en ejecucion (pid 122685)
2026-12-01T19:04:48 [INFO] job=1 job finalizado (codigo 0)
```

To follow one job, search for its id: `grep "job=1 " jobrunner.log`. Cancellations requested with `cancel` are logged with the job id (`job cancelado por solicitud`). The log records the command name, but not its arguments or output, so secrets passed as arguments do not end up in the log.

Rejected requests are logged with their origin (`pid:<pid>` for local clients, `tcp:<ip>:<port>` for remote ones): full queue, wrong protocol version, messages larger than 1 MiB (`solicitud rechazada: frame excede el tamano maximo permitido (cliente: …)`), and TCP clients outside the allowed networks.

---

## Architecture Overview

```
┌──────────────┐  Unix socket (local)  ┌─────────────────────────┐
│ jobrunner-cli│ ◄───────────────────► │    jobrunner-server     │
└──────────────┘                       │  ┌───────────────────┐  │
┌──────────────┐  TCP + allowlist      │  │  epoll reactor    │  │
│ jobrunner-cli│ ◄───────────────────► │  │  (event loop)     │  │
│  (LAN/VPN)   │  length-prefixed JSON │  └──────┬────────────┘  │
└──────────────┘                       │  ┌──────▼────────────┐  │
                                       │  │   JobManager      │  │
                                       │  │ (business logic)  │  │
                                       │  └──┬──────────┬─────┘  │
                                       │  ┌──▼────┐  ┌──▼──────┐ │
                                       │  │SQLite │  │ Process │ │
                                       │  │ Store │  │ Launcher│ │
                                       │  └───────┘  └─────────┘ │
                                       └─────────────────────────┘
```

Key design points (details in `docs/decisions/` and `docs/technical-guide/`):

- **Single-threaded event loop** — all I/O and signal handling happens on one thread using `epoll(7)`.
- **One process per job** — each job runs in its own process group, so it cannot block the server.
- **Length-prefixed framing** — each message has a 4-byte big-endian length header followed by a JSON payload (max 1 MiB). Larger messages close the connection.
- **Protocol version** — requests must carry `"version": 1`; others are rejected explicitly.
- **SQLite storage** — job data and output are persisted in `./data/jobrunner.db` by default.
- **Recovery** — queued jobs are restored in arrival order; jobs interrupted while running are marked `FAILED`, and verified leftover processes are terminated before the server accepts clients.
- **Graceful shutdown** — the server stops accepting requests, cancels running jobs, and escalates from `SIGTERM` to `SIGKILL` to avoid leaving processes behind.

---

## Running the Tests

```bash
ctest --test-dir build --output-on-failure                          # all automated tests
BUILD_DIR=build RUN_ID=run-$(date +%F)-01 verif/scripts/tc-001.sh   # one system test case
```

Test cases are in `verif/test-cases/`, scripts in `verif/scripts/`, and the status of every requirement in `verif/verification-plan/traceability-matrix.md`.

---

## Troubleshooting

| Problem | Cause | Solution |
|---------|-------|----------|
| `connect: No such file or directory` | Server is not running, or wrong socket path | Start the server first and use the same socket path in server and client |
| `connect: Connection refused` (TCP) | Server started without `--tcp-port`, or wrong host/port | Start the server with `--tcp-port` and use `host:port` from `--tcp-bind` |
| Remote client gets no response | Its address is outside `--allow-network` | Add its address or network with `--allow-network`; check the server log for `conexion TCP rechazada` |
| `otra instancia de JobRunner ya usa .../jobrunner.db` | Another server uses the same data directory | Stop the other server or use another `--data-dir` |
| `"el comando no puede estar vacio"` | No command provided | Provide a command: `submit ls` |
| `"cola llena (10 jobs en espera), intenta mas tarde"` | All slots busy and the queue is full | Wait, cancel a job, or start the server with a higher `max_concurrent` |
| `"version de protocolo no soportada (se espera 1)"` | A custom client did not send `"version": 1` | Add `"version": 1` to every request |
| Job remains in `QUEUED` | All execution slots are occupied | Wait for a running job to finish, or cancel one; queued jobs start FIFO |
| Server shutdown takes several seconds | A job is ignoring `SIGTERM` | The server waits up to 5 s before sending `SIGKILL` |

---

## Limitations

| Limitation | Description |
|------------|-------------|
| **No encryption or client authentication** | Remote access relies on a trusted LAN/VPN and the network allowlist. See `docs/modelo-de-amenazas.md` |
| **No configuration file** | All settings are command-line arguments; the queue capacity (10) and the cancel timeout (5 s) are fixed |
| **IPv4 only** | `--tcp-bind` and `--allow-network` accept IPv4 addresses |
| **Local log time** | Log lines use local time without a time zone, while job timestamps in responses are UTC |
| **`list` returns full output** | Large outputs can make a `list` response exceed the 1 MiB message limit |
