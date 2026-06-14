#!/usr/bin/env python3
"""
GCP Compute Engine Python HTTP Server
======================================
Runs on port 8080 as a dependency-free server (stdlib only).
Registered as a systemd service — survives crashes and reboots.

Endpoints:
  GET /           → server info JSON
  GET /health     → health probe (used by GCP Cloud Monitoring uptime check)
  GET /metrics    → basic request-count metrics
  GET /echo?msg=  → echo query param back as JSON

Designed so GCP Cloud Monitoring uptime check polls /health every 1 minute.
"""

import json
import logging
import os
import platform
import signal
import socket
import sys
import time
from http.server import BaseHTTPRequestHandler, HTTPServer
from threading import Lock
from urllib.parse import parse_qs, urlparse

PORT = int(os.environ.get("PORT", 8080))
STARTED_AT = time.time()

# ── Thread-safe request counter ──────────────────────────────────────────
_lock = Lock()
_counters = {"total": 0, "health": 0, "errors": 0}

def _count(key: str = "total"):
    with _lock:
        _counters[key] = _counters.get(key, 0) + 1
        _counters["total"] += 1

# ── Logging ──────────────────────────────────────────────────────────────
logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s  %(levelname)-8s %(message)s",
    datefmt="%Y-%m-%d %H:%M:%S",
    stream=sys.stdout,
)
log = logging.getLogger("pyserver")

# ── Request Handler ──────────────────────────────────────────────────────
class Handler(BaseHTTPRequestHandler):
    server_version = "PyServer/1.0"

    # ── routing ─────────────────────────────────────────────────────────
    def do_GET(self):
        parsed = urlparse(self.path)
        path   = parsed.path
        params = parse_qs(parsed.query)

        routes = {
            "/":        self._handle_root,
            "/health":  self._handle_health,
            "/metrics": self._handle_metrics,
            "/echo":    lambda: self._handle_echo(params),
        }

        handler = routes.get(path, self._handle_404)
        handler()

    # ── endpoint implementations ─────────────────────────────────────────
    def _handle_root(self):
        _count()
        body = {
            "service":     "GCP Python HTTP Server",
            "hostname":    socket.gethostname(),
            "platform":    platform.system(),
            "python":      platform.python_version(),
            "uptime_sec":  round(time.time() - STARTED_AT, 1),
            "port":        PORT,
            "endpoints":   ["/", "/health", "/metrics", "/echo?msg=hello"],
        }
        self._send_json(200, body)

    def _handle_health(self):
        _count("health")
        body = {
            "status":     "healthy",
            "hostname":   socket.gethostname(),
            "uptime_sec": round(time.time() - STARTED_AT, 1),
            "timestamp":  time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        }
        self._send_json(200, body)

    def _handle_metrics(self):
        _count()
        with _lock:
            snap = dict(_counters)
        body = {
            "requests_total":  snap["total"],
            "health_checks":   snap["health"],
            "errors_total":    snap["errors"],
            "uptime_sec":      round(time.time() - STARTED_AT, 1),
        }
        self._send_json(200, body)

    def _handle_echo(self, params):
        _count()
        msg = params.get("msg", ["(no message)"])[0]
        body = {
            "echo":      msg,
            "from_host": socket.gethostname(),
            "at":        time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        }
        self._send_json(200, body)

    def _handle_404(self):
        _count("errors")
        self._send_json(404, {"error": "not found", "path": self.path})

    # ── helpers ──────────────────────────────────────────────────────────
    def _send_json(self, code: int, data: dict):
        payload = json.dumps(data, indent=2).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(payload)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(payload)

    def log_message(self, fmt, *args):
        log.info("%-20s  %s", self.address_string(), fmt % args)


# ── Graceful shutdown on SIGTERM (systemd sends SIGTERM on stop) ─────────
def _shutdown(sig, frame):
    log.info("Received signal %d — shutting down", sig)
    sys.exit(0)

signal.signal(signal.SIGTERM, _shutdown)
signal.signal(signal.SIGINT,  _shutdown)


# ── Entry point ──────────────────────────────────────────────────────────
if __name__ == "__main__":
    server = HTTPServer(("0.0.0.0", PORT), Handler)
    log.info("Listening on 0.0.0.0:%d", PORT)
    log.info("Endpoints: / | /health | /metrics | /echo?msg=<text>")
    server.serve_forever()
