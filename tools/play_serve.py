# -*- coding: utf-8 -*-
"""本地试玩服务：python tools/play_serve.py [port]
serve export/builds/web/，补 wasm MIME；Godot 单线程导出无需 COOP/COEP 头。
浏览器开 http://127.0.0.1:8321/index.html（手机同局域网用本机 IP）。
"""
import http.server, functools, sys, os

PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8321
ROOT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "export", "builds", "web")

class Handler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".wasm": "application/wasm",
        ".pck": "application/octet-stream",
        ".js": "text/javascript",
    }
    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

if __name__ == "__main__":
    os.chdir(ROOT)
    with http.server.ThreadingHTTPServer(("0.0.0.0", PORT), Handler) as httpd:
        print(f"Serving {ROOT} at http://127.0.0.1:{PORT}/index.html")
        httpd.serve_forever()