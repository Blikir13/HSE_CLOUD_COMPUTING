"""One writer per VM. Only the worker touches pending.jsonl."""
from datetime import datetime, timezone
import http.server
import json
import os
from pathlib import Path
import signal
import threading
import time
from urllib.parse import urlencode
from urllib.request import Request, urlopen

HOST = os.environ["BACKEND"]
DB = os.environ["CLICKHOUSE"]
ROOT = Path(os.environ.get("SPOOL", "/var/lib/logbroker"))
ACTIVE = ROOT / "active.jsonl"
PENDING = ROOT / "pending.jsonl"
LOCK = threading.Lock()
STOP = threading.Event()
DRAIN = threading.Event()


def query(sql, body=b""):
    url = DB + "/?" + urlencode({"query": sql, "wait_end_of_query": 1})
    with urlopen(Request(url, data=body), timeout=5) as response:
        return response.read()


def sync_dir():
    fd = os.open(ROOT, os.O_RDONLY)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def append(data):
    with LOCK, ACTIVE.open("ab") as out:
        start = out.tell()
        try:
            out.write(data)
            out.flush()
            os.fsync(out.fileno())
            sync_dir()
        except OSError:
            out.truncate(start)
            raise


def send():
    with LOCK:
        if not PENDING.exists():
            if not ACTIVE.exists() or not ACTIVE.stat().st_size:
                return False
            ACTIVE.replace(PENDING)
            sync_dir()
    with PENDING.open("rb") as batch:
        query("INSERT INTO default.logs (received, backend, level, message) FORMAT JSONEachRow", batch)
    print(f"insert backend={HOST} bytes={PENDING.stat().st_size} t={time.monotonic():.3f}", flush=True)
    PENDING.unlink()
    sync_dir()
    return True


def worker():
    while True:
        time.sleep(1)
        draining = DRAIN.is_set()
        try:
            sent = send()
        except Exception as exc:
            print("pending retained:", exc, flush=True)
            if draining:
                return
            continue
        if draining and not sent:
            return


class Handler(http.server.BaseHTTPRequestHandler):
    timeout = 5

    def reply(self, status, data):
        self.send_response(status)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("X-Backend", HOST)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path == "/healthcheck":
            self.reply(200, b"OK\n")
        elif self.path == "/show_create_table":
            try:
                self.reply(200, query("SHOW CREATE TABLE default.logs FORMAT TabSeparatedRaw"))
            except OSError:
                self.reply(503, b"database unavailable\n")
        else:
            self.send_error(404)

    def do_POST(self):
        if self.path != "/write_log":
            return self.send_error(404)
        try:
            length = int(self.headers.get("Content-Length", "0"))
            if not 0 < length <= 1048576:
                return self.send_error(400)
            raw = self.rfile.read(length)
            if self.headers.get_content_type() == "application/json":
                entry = json.loads(raw.decode())
                if not isinstance(entry, dict) or not isinstance(entry.get("message"), str):
                    return self.send_error(400)
                lines = [entry["message"]]
                level = entry.get("level", "INFO")
                if not isinstance(level, str):
                    return self.send_error(400)
            else:
                lines = raw.decode().splitlines()
                level = "INFO"
            if len(raw) != length or not 1 <= len(lines) <= 10000:
                return self.send_error(400)
            timestamp = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M:%S.%f")[:-3]
            rows = [json.dumps(dict(received=timestamp, backend=HOST, level=level, message=line)) for line in lines]
            append(("\n".join(rows) + "\n").encode())
        except ValueError:
            return self.send_error(400)
        except OSError:
            return self.send_error(503)
        self.reply(200, (HOST + "\n").encode())


if __name__ == "__main__":
    ROOT.mkdir(exist_ok=True, parents=True)
    # A kill mid-write may leave one unacknowledged, incomplete line.
    if ACTIVE.exists():
        with ACTIVE.open("rb+") as f:
            end = 0
            for line in f:
                if line.endswith(b"\n"):
                    end += len(line)
            f.truncate(end)
    for sig in (signal.SIGTERM, signal.SIGINT):
        signal.signal(sig, lambda *_: STOP.set())
    with http.server.HTTPServer(("0.0.0.0", int(os.getenv("PORT", "8080"))), Handler) as server:
        server.timeout = .2
        thread = threading.Thread(target=worker)
        thread.start()
        while not STOP.is_set():
            server.handle_request()
        DRAIN.set()
        thread.join()
