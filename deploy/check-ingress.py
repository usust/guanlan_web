"""Check for HTTP handshake packets from this Actions runner, without reading payloads."""

from pathlib import Path
import socket
import subprocess
import sys
import time
from urllib.request import build_opener, ProxyHandler


def check_handshake(ssh_connection, port):
    port_bytes = port.to_bytes(2, "big")
    runner_ip, _, server_ip, _ = ssh_connection.split()
    counts = {'SYN': 0, 'SYN-ACK': 0}
    with socket.socket(socket.AF_PACKET, socket.SOCK_DGRAM, socket.htons(0x0800)) as packets:
        packets.settimeout(0.5)
        print('Observer ready', flush=True)
        deadline = time.monotonic() + 12
        while time.monotonic() < deadline:
            try:
                data = packets.recv(34)  # IPv4 header and the first 14 bytes of the TCP header only
            except socket.timeout:
                continue
            if len(data) != 34 or data[0] != 0x45 or data[9] != 6:
                continue
            src, dst = socket.inet_ntoa(data[12:16]), socket.inet_ntoa(data[16:20])
            if src == runner_ip and dst == server_ip and data[22:24] == port_bytes and data[33] & 0x12 == 0x02:
                counts['SYN'] += 1
            if src == server_ip and dst == runner_ip and data[20:22] == port_bytes and data[33] & 0x12 == 0x12:
                counts['SYN-ACK'] += 1
    print(f"Public HTTP handshake: incoming SYN={counts['SYN']}, outgoing SYN-ACK={counts['SYN-ACK']}")


if __name__ == '__main__':
    port = int(sys.argv[2])
    current = Path('/var/www/guanlan_web/current')
    entry_files = [current / 'index.html', *sorted((current / 'assets').glob('index-*.js')),
                   *sorted((current / 'assets').glob('index-*.css'))]
    http = build_opener(ProxyHandler({}))
    for file in entry_files:
        url = f'http://38.175.207.19:{port}/' + str(file.relative_to(current))
        with http.open(url, timeout=5) as response:
            if response.read(file.stat().st_size + 1) != file.read_bytes():
                raise ValueError(f'Unexpected content at {url}')
        print('Verified from the server via its public interface:', file.name)
    try:
        check_handshake(sys.argv[1], port)
    except OSError as error:
        print(f'Packet observation unavailable ({error.strerror})')
    try:
        rules = subprocess.run(['iptables', '-S', 'INPUT'], capture_output=True, text=True, check=True)
        targets = [line.split(' -j ')[1].split()[0] for line in rules.stdout.splitlines() if ' -j ' in line]
        print('IPv4 INPUT rule targets in order:', ', '.join(targets) or '(none)')
    except (OSError, subprocess.CalledProcessError):
        print('IPv4 INPUT rules unavailable')
