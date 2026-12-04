"""Run on the web server with a build archive on stdin."""

import fcntl
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time
from urllib.request import Request, urlopen


def homepage_mismatch(html):
    welcome = b'<title>welcome to nginx!</title>' in html.lower()
    message = 'Nginx returned its welcome page' if welcome else 'The web server returned a different index.html'
    # nginx -T may include private configuration. Report only the two site-specific checks.
    try:
        config = subprocess.run(['nginx', '-T'], capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.TimeoutExpired):
        return f'{message}. Could not inspect the Nginx configuration.'
    if config.returncode != 0:
        return f'{message}. nginx -T failed for the deployment account.'
    host = bool(re.search(r'^\s*server_name\s+[^;#]*?(?<!\S)38\.175\.207\.19(?=[\s;])', config.stdout, re.M))
    root = bool(re.search(r'^\s*root\s+/var/www/guanlan_web/current/?\s*;', config.stdout, re.M))
    return f'{message}. nginx -T contains the Guanlan server_name: {host}, site root: {root}.'


def publish(root, archive, expected_digest, url):
    releases = root / 'releases'
    releases.mkdir(exist_ok=True)
    current = root / 'current'
    previous = os.readlink(current) if current.is_symlink() else None
    if current.exists() and previous is None:
        raise RuntimeError(f'{current} must be a release symlink')

    with tempfile.TemporaryFile() as bundle:
        digest = hashlib.sha256()
        for chunk in iter(lambda: archive.read(1024 * 1024), b''):
            digest.update(chunk)
            bundle.write(chunk)
        if digest.hexdigest() != expected_digest:
            raise ValueError('Incomplete or corrupt build archive')
        bundle.seek(0)
        release = Path(tempfile.mkdtemp(prefix='web-', dir=releases))
        pending = root / ('.current-' + release.name)
        try:
            subprocess.run(['tar', '-xzf', '-', '-C', release], stdin=bundle, check=True)
            index = (release / 'index.html').read_bytes()
            if not index:
                raise ValueError('The build contains an empty index.html')
            release.chmod(0o755)
            pending.symlink_to(release.relative_to(root))
            pending.replace(current)
            try:
                request = Request(url, headers={'Host': '38.175.207.19'})
                with urlopen(request, timeout=10) as response:
                    homepage = response.read(max(len(index) + 1, 4096))
                    if homepage != index:
                        raise RuntimeError(homepage_mismatch(homepage))
            except BaseException:
                if previous is None:
                    current.unlink()
                else:
                    pending.symlink_to(previous)
                    pending.replace(current)
                raise
        finally:
            if pending.is_symlink():
                pending.unlink()
            if current.resolve() != release:
                shutil.rmtree(release)

    for old in releases.glob('web-*'):
        if old.is_dir() and not old.is_symlink() and old not in (release, root / (previous or '.')):
            if old.stat().st_mtime < time.time() - 7 * 86400:
                shutil.rmtree(old)
    print(f'Published and verified {release.name}')


if __name__ == '__main__':
    site_root = Path('/var/www/guanlan_web')
    with (site_root / '.publish.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        publish(site_root, sys.stdin.buffer, sys.argv[1], f'http://127.0.0.1:{int(sys.argv[2])}/')
