#!/usr/bin/env python3
"""Checkbit – Notion proxy chạy ngay trên máy (thay cho Cloudflare Worker).

Notion không cho trình duyệt gọi API trực tiếp (CORS), nên Checkbit gửi yêu cầu
qua proxy nhỏ này. Proxy chỉ nghe ở 127.0.0.1 (máy khác không vào được) và chỉ
chuyển tiếp tới api.notion.com, cùng ảnh đính kèm trên kho file của Notion.
Token Notion do Checkbit gửi kèm từng yêu cầu; proxy không lưu gì.

Chạy:   python3 notion-proxy.py          (cổng mặc định 8787)
Trong Checkbit, ô "Địa chỉ proxy CORS":  http://127.0.0.1:8787/
Dừng:   Ctrl+C
"""
import http.server
import json
import sys
import urllib.error
import urllib.request

PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8787
API = 'https://api.notion.com/'
# Ảnh trong trang Notion là link có hạn trên S3 / file.notion.so – chỉ cho phép đọc (GET)
FILES = ('https://prod-files-secure.s3.', 'https://s3.us-west-2.amazonaws.com/', 'https://file.notion.so/')


class Proxy(http.server.BaseHTTPRequestHandler):
    def _cors(self):
        self.send_header('Access-Control-Allow-Origin', '*')
        self.send_header('Access-Control-Allow-Headers', 'Authorization,Content-Type,Notion-Version')
        self.send_header('Access-Control-Allow-Methods', 'GET,POST,PATCH,OPTIONS')
        self.send_header('Access-Control-Allow-Private-Network', 'true')

    def _reply(self, code, data, ctype='application/json'):
        self.send_response(code)
        self._cors()
        self.send_header('Content-Type', ctype)
        self.send_header('Content-Length', str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_OPTIONS(self):
        self.send_response(204)
        self._cors()
        self.end_headers()

    def _forward(self):
        target = self.path[1:]
        is_api = target.startswith(API)
        is_file = self.command == 'GET' and target.startswith(FILES)
        if not (is_api or is_file):
            return self._reply(403, b'{"message":"Proxy: only api.notion.com is allowed"}')
        size = int(self.headers.get('Content-Length') or 0)
        body = self.rfile.read(size) if size else None
        headers = {}
        if is_api:
            headers = {'Authorization': self.headers.get('Authorization', ''),
                       'Notion-Version': self.headers.get('Notion-Version', '2022-06-28'),
                       'Content-Type': 'application/json'}
        req = urllib.request.Request(target, data=body if self.command != 'GET' else None,
                                     method=self.command, headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=30) as r:
                return self._reply(r.status, r.read(), r.headers.get('Content-Type', 'application/json'))
        except urllib.error.HTTPError as e:
            return self._reply(e.code, e.read(), e.headers.get('Content-Type', 'application/json'))
        except Exception as e:  # mạng lỗi, DNS, SSL…
            return self._reply(502, json.dumps({'message': 'Proxy: ' + str(e)}).encode())

    do_GET = do_POST = do_PATCH = _forward

    def log_message(self, fmt, *args):
        sys.stderr.write('%s %s\n' % (self.command, self.path[1:][:110]))


if __name__ == '__main__':
    print('Checkbit Notion proxy: http://127.0.0.1:%d/  (Ctrl+C để dừng)' % PORT, flush=True)
    try:
        http.server.ThreadingHTTPServer(('127.0.0.1', PORT), Proxy).serve_forever()
    except KeyboardInterrupt:
        pass
