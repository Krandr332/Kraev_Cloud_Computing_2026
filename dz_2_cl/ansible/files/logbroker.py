#!/usr/bin/env python3
"""Logbroker: приём логов по HTTP с персистентным файловым буфером.

Инварианты:
1. Строки записываются в файл буфера (fsync) ДО ответа 200 OK (at-least-once).
2. Фоновый воркер не чаще 1 раза в секунду забирает накопленные файлы,
   вставляет их батчем в ClickHouse (HTTP, порт 8123) и удаляет файл
   только после подтверждения вставки.
3. После перезапуска неотправленные файлы догружаются в базу; при штатной
   остановке (SIGTERM) текущий буфер сбрасывается в ClickHouse.

Только стандартная библиотека Python, без внешних зависимостей.
"""

import glob
import json
import os
import signal
import sys
import threading
import time
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

BUFFER_DIR = os.environ.get("LB_BUFFER_DIR", "/var/lib/logbroker/buffer")
CH_HOST = os.environ.get("CH_HOST", "127.0.0.1")
CH_PORT = os.environ.get("CH_PORT", "8123")
TABLE = "default.kek"
FLUSH_INTERVAL = float(os.environ.get("LB_FLUSH_INTERVAL", "1"))
LISTEN_HOST = os.environ.get("LB_HOST", "0.0.0.0")
LISTEN_PORT = int(os.environ.get("LB_PORT", "8080"))

CREATE_TABLE_SQL = (
    "CREATE TABLE IF NOT EXISTS default.kek (\n"
    "    `a` Int32,\n"
    "    `b` String\n"
    ") ENGINE = MergeTree()\n"
    "PRIMARY KEY a\n"
    "ORDER BY a"
)

stop = threading.Event()
_seq = 0
_seq_lock = threading.Lock()


def log(msg):
    print(time.strftime("%Y-%m-%d %H:%M:%S") + " " + msg, flush=True)


def next_buffer_name():
    global _seq
    with _seq_lock:
        _seq += 1
        return "buf_{0:06d}_{1}.log".format(_seq, int(time.time() * 1000))


def write_buffer_file(rows):
    """Последовательно записать строки в файл буфера и зафиксировать на диске."""
    path = os.path.join(BUFFER_DIR, next_buffer_name())
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o644)
    try:
        with os.fdopen(fd, "w") as f:
            for a, b in rows:
                f.write(json.dumps([a, b]))
                f.write("\n")
            f.flush()
            os.fsync(f.fileno())
    except BaseException:
        try:
            os.unlink(path)
        except OSError:
            pass
        raise
    return path


def ch_escape(s):
    return s.replace("\\", "\\\\").replace("'", "''")


def ch_insert(rows):
    values = ",".join("({0},'{1}')".format(a, ch_escape(b)) for a, b in rows)
    query = "INSERT INTO {0} VALUES {1}".format(TABLE, values)
    req = urllib.request.Request(
        "http://{0}:{1}/?database=default".format(CH_HOST, CH_PORT),
        data=query.encode("utf-8"),
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=10) as resp:
        resp.read()


def take_pending_files():
    """Атомарно забрать все файлы буфера (rename в *.sending)."""
    taken = []
    for path in sorted(glob.glob(os.path.join(BUFFER_DIR, "buf_*.log"))):
        sending = path + ".sending"
        try:
            os.rename(path, sending)
            taken.append(sending)
        except FileNotFoundError:
            pass
    return taken


def flush_once():
    """Один проход: все ожидающие файлы объединяются в ОДИН INSERT в ClickHouse."""
    taken = take_pending_files()
    if not taken:
        return 0

    rows = []
    usable = []
    for path in taken:
        name = os.path.basename(path)
        try:
            with open(path) as f:
                file_rows = [json.loads(line) for line in f if line.strip()]
        except Exception as e:
            log("read error {0}: {1}".format(name, e))
            continue
        if file_rows:
            rows.extend(file_rows)
            usable.append(path)
        else:
            try:
                os.unlink(path)
            except OSError:
                pass

    if not rows:
        return 0

    try:
        ch_insert(rows)
        for path in usable:
            os.unlink(path)
        log(
            "flushed {0} rows to clickhouse ({1} file(s))".format(
                len(rows), len(usable)
            )
        )
        return len(rows)
    except Exception as e:
        log("insert failed ({0} rows): {1}, will retry".format(len(rows), e))
        for path in usable:
            try:
                os.rename(path, path[: -len(".sending")])
            except FileNotFoundError:
                pass
        return 0


def worker():
    while not stop.is_set():
        time.sleep(FLUSH_INTERVAL)
        if stop.is_set():
            break
        try:
            flush_once()
        except Exception as e:
            log("flush error: {0}".format(e))


class Handler(BaseHTTPRequestHandler):
    def _send(self, code, body):
        data = json.dumps(body).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path == "/healthcheck":
            self._send(200, {"status": "ok"})
        elif self.path == "/show_create_table":
            self._send(200, {"sql": CREATE_TABLE_SQL})
        else:
            self._send(404, {"error": "not found"})

    def do_POST(self):
        if self.path != "/write_log":
            self._send(404, {"error": "not found"})
            return
        length = int(self.headers.get("Content-Length", 0))
        raw = self.rfile.read(length)
        try:
            payload = json.loads(raw)
        except Exception:
            self._send(400, {"error": "invalid json"})
            return
        if isinstance(payload, dict) and "logs" in payload:
            rows = payload["logs"]
        elif isinstance(payload, list):
            rows = payload
        else:
            self._send(400, {"error": 'expected {"logs": [[a, b], ...]}'})
            return
        norm = []
        for r in rows:
            if not isinstance(r, (list, tuple)) or len(r) != 2:
                self._send(400, {"error": "each row must be [a, b]"})
                return
            try:
                norm.append((int(r[0]), str(r[1])))
            except (TypeError, ValueError):
                self._send(400, {"error": "a must be int, b must be string"})
                return
        try:
            write_buffer_file(norm)
        except Exception as e:
            self._send(500, {"error": str(e)})
            return
        self._send(200, {"accepted": len(norm)})

    def log_message(self, fmt, *args):
        log("http " + (fmt % args))


def main():
    os.makedirs(BUFFER_DIR, exist_ok=True)
    signal.signal(signal.SIGTERM, lambda s, f: stop.set())
    signal.signal(signal.SIGINT, lambda s, f: stop.set())

    t = threading.Thread(target=worker, daemon=True)
    t.start()
    log(
        "logbroker listening on {0}:{1}, buffer={2}, clickhouse={3}:{4}".format(
            LISTEN_HOST, LISTEN_PORT, BUFFER_DIR, CH_HOST, CH_PORT
        )
    )

    server = ThreadingHTTPServer((LISTEN_HOST, LISTEN_PORT), Handler)
    threading.Thread(
        target=server.serve_forever, kwargs={"poll_interval": 0.5}, daemon=True
    ).start()

    stop.wait()
    server.server_close()
    t.join(timeout=10)
    flushed = flush_once()
    log("stopped, final flush sent {0} rows".format(flushed))


if __name__ == "__main__":
    main()
