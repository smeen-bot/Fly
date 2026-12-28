"""Self-check against a pretend War Thunder page: python tools/flight_recorder/test_record.py"""
import json
import tempfile
import threading
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

from record import record

calls = {"state": 0}


class Page(BaseHTTPRequestHandler):
    def do_GET(self):
        name = self.path.strip("/")
        if name == "state":
            calls["state"] += 1
            # Hangar, then flying with one garbled reply, then back to the hangar.
            n = calls["state"]
            body = b"{broken" if n == 5 else json.dumps(
                {"valid": True, "TAS, km/h": 800 + n, "Ny": 1.0} if 2 < n < 12 else {"valid": False}).encode()
        else:
            body = b'{"valid": true, "type": "f_16am"}'
        self.send_response(200)
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *_):
        pass


server = HTTPServer(("127.0.0.1", 0), Page)
threading.Thread(target=server.serve_forever, daemon=True).start()
beeps = []
with tempfile.TemporaryDirectory() as folder:
    path = record(f"http://127.0.0.1:{server.server_port}", Path(folder), 4, beeps.append)
    lines = [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines()]
    assert len(lines) == 8, len(lines)
    assert lines[0]["state"]["TAS, km/h"] == 803 and lines[0]["indicators"]["type"] == "f_16am"
    assert all(a["t"] < b["t"] for a, b in zip(lines, lines[1:]))
    assert beeps == [1000, 500, 1000, 500], beeps
    server.shutdown()
    server.server_close()
    assert record(f"http://127.0.0.1:{server.server_port}", Path(folder), 1, beeps.append) is None  # game closed
print("OK")
