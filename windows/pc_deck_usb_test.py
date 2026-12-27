#!/usr/bin/env python3
"""PC Deck 3.0 phase 1: local USB transport test. Python standard library only."""
import argparse
import http.server
import plistlib
import secrets
import select
import socket
import socketserver
import struct
import threading
from redeck_limits import BoundedConnections

MUX_ADDRESS = ('127.0.0.1', 27015)
LOOPBACK = '127.0.0.1'
HTTP_PORT = 18780
SSH_PROXY_PORT = 2222
HEADER = struct.Struct('<IIII')
TEST_CODE = secrets.token_hex(3).upper()


def read_exact(sock, length):
    data = bytearray()
    while len(data) < length:
        chunk = sock.recv(length - len(data))
        if not chunk:
            raise ConnectionError('Apple USB service closed the connection')
        data.extend(chunk)
    return bytes(data)


def mux_request(sock, message, **fields):
    body = plistlib.dumps(dict(MessageType=message, ClientVersionString='PCDeck-USB-Test',
                               ProgName='PCDeck', kLibUSBMuxVersion=3, **fields))
    sock.sendall(HEADER.pack(HEADER.size + len(body), 1, 8, 1) + body)
    length, version, kind, tag = HEADER.unpack(read_exact(sock, HEADER.size))
    if not HEADER.size <= length <= 8 * 1024 * 1024 or (version, kind, tag) != (1, 8, 1):
        raise RuntimeError('Unexpected USB multiplexing response')
    response = plistlib.loads(read_exact(sock, length - HEADER.size))
    if not isinstance(response, dict):
        raise RuntimeError('Invalid USB multiplexing response')
    return response


def usb_devices():
    with socket.create_connection(MUX_ADDRESS, timeout=5) as sock:
        reply = mux_request(sock, 'ListDevices')
    if 'DeviceList' not in reply:
        raise RuntimeError('Apple USB service did not return a device list: ' + str(reply))
    return [d for d in reply['DeviceList'] if d.get('Properties', {}).get('ConnectionType') == 'USB']


def choose_device(serial=None):
    devices = usb_devices()
    if serial is not None:
        devices = [d for d in devices if d.get('Properties', {}).get('SerialNumber') == serial]
    if len(devices) != 1:
        raise RuntimeError('Expected exactly one matching USB Apple device; found %d. Disconnect other Apple devices and unlock the iPod.' % len(devices))
    return devices[0]


def connect_device(serial, port):
    device = choose_device(serial)
    sock = socket.create_connection(MUX_ADDRESS, timeout=5)
    try:
        reply = mux_request(sock, 'Connect', DeviceID=device['DeviceID'], PortNumber=socket.htons(port))
        if reply.get('Number') != 0:
            raise RuntimeError('USB connection to iPod port %d rejected: %s. Is OpenSSH installed and running?' % (port, reply))
        sock.settimeout(None)
        return sock
    except BaseException:
        sock.close()
        raise


def relay(a, b):
    # Preserve TCP half-closes while copying the opaque SSH byte stream.
    peers = {a: b, b: a}
    readable = [a, b]
    while readable:
        ready, _, _ = select.select(readable, [], [], 1)
        for src in ready:
            dst = peers[src]
            data = src.recv(65536)
            if data:
                dst.sendall(data)
            else:
                readable.remove(src)
                try:
                    dst.shutdown(socket.SHUT_WR)
                except OSError:
                    pass


class SSHRelay(socketserver.BaseRequestHandler):
    def handle(self):
        try:
            with connect_device(self.server.device_serial, 22) as upstream:
                relay(self.request, upstream)
        except (OSError, RuntimeError) as exc:
            print('USB SSH relay:', exc, flush=True)


class Proxy(BoundedConnections, socketserver.ThreadingTCPServer):
    max_connections = 8
    daemon_threads = True
    allow_reuse_address = False

    def server_bind(self):
        if hasattr(socket, "SO_EXCLUSIVEADDRUSE"):
            self.socket.setsockopt(socket.SOL_SOCKET, socket.SO_EXCLUSIVEADDRUSE, 1)
        super().server_bind()


class Proof(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path.split('?', 1)[0] != '/':
            self.send_error(404)
            return
        body = ('<!DOCTYPE html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">'
                '<title>PC Deck USB Test</title></head><body style="background:#16121e;color:white;font:18px Helvetica,Arial;padding:20px">'
                '<h2 style="color:#b99aff">PC Deck 3.0</h2><p>USB transport test</p><p>PC response code:</p>'
                '<h1>' + TEST_CODE + '</h1><p>Compare this with the code on your Windows PC.</p>'
                '<p>Wi-Fi and Bluetooth should be off on the iPod.</p></body></html>').encode('utf-8')
        self.send_response(200)
        self.send_header('Content-Type', 'text/html; charset=utf-8')
        self.send_header('Content-Length', str(len(body)))
        self.send_header('Cache-Control', 'no-store, no-cache, must-revalidate')
        self.send_header('Pragma', 'no-cache')
        self.send_header('Expires', '0')
        self.end_headers()
        self.wfile.write(body)
        print('HTTP proof page served; code:', TEST_CODE, flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--list', action='store_true', help='Only check the Apple USB service and list USB devices')
    args = parser.parse_args()
    try:
        if args.list:
            devices = usb_devices()
            print('USB Apple devices:', len(devices))
            for d in devices:
                p = d.get('Properties', {})
                print('Device ID:', d.get('DeviceID'), '| Product ID:', p.get('ProductID'), '| USB')
            return 0 if devices else 1
        device = choose_device()
        serial = device.get('Properties', {}).get('SerialNumber')
        if not serial:
            raise RuntimeError('USB service did not report a device serial number')
        with Proxy((LOOPBACK, SSH_PROXY_PORT), SSHRelay) as proxy:
            proxy.device_serial = serial
            with http.server.ThreadingHTTPServer((LOOPBACK, HTTP_PORT), Proof) as httpd:
                thread = threading.Thread(target=proxy.serve_forever, daemon=True)
                thread.start()
                print('USB device found. Local SSH relay ready: 127.0.0.1:2222')
                print('Local HTTP test: http://127.0.0.1:18780/')
                print('PC response code:', TEST_CODE)
                print('Leave this terminal running. Open a separate PowerShell window.')
                print('After SSH reverse forwarding succeeds, open the same HTTP URL in iPod Safari.')
                try:
                    httpd.serve_forever()
                finally:
                    proxy.shutdown()
                    thread.join()
    except KeyboardInterrupt:
        print('\nStopped.')
    except (OSError, RuntimeError, ValueError) as exc:
        print('TEST FAILED:', exc)
        print('Check Apple Mobile Device Service, USB cable, connected device and local ports.')
        return 1
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
