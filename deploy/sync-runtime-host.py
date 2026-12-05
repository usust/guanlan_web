"""Add the upstream request header to the existing Guanlan site on this listener."""
import ipaddress
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
from urllib.parse import urlsplit


def site_patch(text, port, template):
    # Operate only on a dedicated Guanlan server file and an unambiguous API
    # location. Sites with unrelated virtual hosts must be edited separately.
    if not re.search(r'^\s*root\s+/var/www/guanlan_web/current/?\s*;', text, re.M):
        return None
    if not re.search(r'^\s*listen\s+(?:[^ ;]+:)?' + str(port) + r'(?:[ \t]+[^;\n]*)?;', text, re.M):
        return None
    if len(re.findall(r'^\s*server\s*\{', text, re.M)) != 1:
        raise ValueError('Ambiguous Guanlan server block')
    locations = list(re.finditer(r'(?m)^\s*location\s+(?:\^~\s+)?/api/\s*\{(?P<body>[^{}]*)\}', text))
    if len(locations) != 1:
        raise ValueError('Could not identify a unique /api/ location')
    loc = locations[0]
    target = re.search(r'(?m)^(?P<indent>[ \t]*)proxy_pass\s+(?P<url>https?://[^\s;]+)\s*;', loc['body'])
    if not target:
        raise ValueError('Missing HTTP proxy_pass in the Guanlan API location')
    # Set the response header at http level to preserve inherited security headers.
    # If this site overrides add_header, extend its existing set at the same level.
    response_header = 'add_header X-Guanlan-Runtime-Peer $guanlan_runtime_peer;'
    directives = re.findall(r'(?m)^ +((?:proxy_set_header X-Guanlan-Backend|proxy_hide_header X-Guanlan-Runtime-Peer)\b[^;]*;)$', template)
    if len(directives) != 2:
        raise ValueError('Invalid runtime header template')
    if re.search(r'(?m)^\s*add_header\s+', loc['body']):
        directives.append(response_header)
    missing = []
    for directive in directives:
        name = ' '.join(directive.rstrip(';').split()[:2])
        existing = re.findall(r'(?im)^\s*(' + name.replace(' ', r'\s+') + r'\b[^;]*;)', loc['body'])
        if existing and [' '.join(value.split()).lower() for value in existing] != [directive.lower()]:
            raise ValueError('Existing runtime header requires review')
        if not existing:
            missing.append('\n' + target['indent'] + directive)
    offset = loc.start('body') + target.end()
    text = text[:offset] + ''.join(missing) + text[offset:]
    server_start = re.search(r'(?m)^\s*server\s*\{', text).end()
    body = text[server_start:]
    # Drop nested location/if blocks when checking directives on the server itself.
    top = body
    while re.search(r'\{[^{}]*\}', top):
        top = re.sub(r'\{[^{}]*\}', ' ', top)
    if re.search(r'(?m)^\s*add_header\s+', top) and response_header not in top:
        text = text[:server_start] + '\n    ' + response_header + body
    maps = template.split('\nserver {', 1)[0].rstrip() + '\n\n'
    if not text.startswith(maps):
        if '$guanlan_peer_is_public' in text:
            raise ValueError('Existing runtime peer maps require review')
        text = maps + text
    return text, urlsplit(target['url']).hostname


def replace(path, text):
    stat = path.stat()
    with tempfile.NamedTemporaryFile(mode='w', dir=path.parent, delete=False) as f:
        tmp = Path(f.name)
        try:
            f.write(text)
            f.flush()
            os.fchmod(f.fileno(), stat.st_mode & 0o7777)
            os.fchown(f.fileno(), stat.st_uid, stat.st_gid)
            os.replace(tmp, path)
        finally:
            tmp.unlink(missing_ok=True)


def sync(port, template):
    dump = subprocess.run(['nginx', '-T'], capture_output=True, text=True, check=True).stdout
    parts = re.split(r'(?m)^# configuration file (/.+):\n', dump)
    candidates = {}
    for filename, text in zip(parts[1::2], parts[2::2]):
        if site_patch(text, port, template):
            path = Path(filename).resolve(strict=True)
            candidates[path] = path.read_text()
    if not candidates:
        print('No existing Guanlan site on this listener')
        return 3
    if len(candidates) != 1:
        raise ValueError('Multiple Guanlan sites on this listener')
    path, original = candidates.popitem()
    updated, host = site_patch(original, port, template)
    if updated != original:
        replace(path, updated)
    try:
        subprocess.run(['nginx', '-t'], check=True)
        subprocess.run(['nginx', '-s', 'reload'], check=True)
    except BaseException:
        if updated != original:
            replace(path, original)
            subprocess.run(['nginx', '-t'], check=True)
            subprocess.run(['nginx', '-s', 'reload'], check=True)
        raise
    # Never dump the server configuration, upstream URL, credentials or paths.
    try:
        public = ipaddress.ip_address(host).is_global
    except ValueError:
        public = bool(host and '.' in host and not host.endswith(('.local', '.internal')) and '$' not in host)
    print('Forwarding the configured backend host; publicly addressable upstream:', 'yes' if public else 'no')
    return 0


if __name__ == '__main__':
    sys.exit(sync(int(sys.argv[1]), sys.stdin.read()))
