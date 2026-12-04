#!/bin/sh
# Executed on the server. The repository's nginx.conf arrives on stdin.
set -eu

config=$(nginx -T)
if printf '%s\n' "$config" | grep -Eq '^[[:space:]]*include[[:space:]]+/etc/nginx/conf\.d/\*\.conf;'; then
    target=/etc/nginx/conf.d/guanlan_web.conf
elif printf '%s\n' "$config" | grep -Eq '^[[:space:]]*include[[:space:]]+/etc/nginx/sites-enabled/\*;'; then
    target=/etc/nginx/sites-enabled/guanlan_web.conf
else
    echo 'No supported Nginx site include directory is active.' >&2
    exit 1
fi

candidate=$(mktemp "$(dirname "$target")/.guanlan_web.XXXXXX")
trap 'rm -f "$candidate"' EXIT
cat > "$candidate"

created=false
if [ -e "$target" ] || [ -L "$target" ]; then
    if ! cmp -s "$candidate" "$target"; then
        echo "Existing $target differs from deploy/nginx.conf. Leaving it in place." >&2
        exit 1
    fi
else
    if printf '%s\n' "$config" | grep -Eq '^[[:space:]]*server_name[[:space:]]+([^;#]*[[:space:]])?38\.175\.207\.19[[:space:];]'; then
        echo 'An existing virtual host already serves this IP. Check its configuration first.' >&2
        exit 1
    fi
    chmod 0644 "$candidate"
    ln "$candidate" "$target"
    created=true
fi

if nginx -t && nginx -s reload; then
    echo "Enabled Guanlan site at $target"
else
    if [ "$created" = true ]; then rm -f "$target"; fi
    exit 1
fi

# First-time setup diagnostics for the public HTTP check. Limit output to this service.
if command -v ss >/dev/null; then
    ss -H -ltn 'sport = :80' | awk '{ print "HTTP listener:", $4 }'
fi
if command -v ip >/dev/null; then
    if ip -o -4 addr show | grep -Fq ' 38.175.207.19/'; then
        echo 'Public IPv4 is assigned to the server.'
    else
        echo 'Public IPv4 is not assigned to a server interface.'
    fi
fi
printf '%s\n' "${SSH_CONNECTION:-}" | awk 'NF == 4 {print "Server-side SSH port:", $4}'
if command -v ufw >/dev/null; then
    LC_ALL=C ufw status | awk '/^Status:/ || /^80(\/tcp)?[[:space:]]/ {print "ufw:", $0}'
fi
if command -v iptables >/dev/null; then
    iptables -S INPUT | awk '/^-P INPUT/ {print "IPv4 input policy:", $3} /--dport 80 / && / -j (ACCEPT|DROP|REJECT)/ {print "HTTP rule target:", $NF}'
fi
if command -v nft >/dev/null; then
    nft list ruleset | awk '/hook input / && /policy / {print "nft input policy:", $(NF-1), $NF} /tcp dport 80 / && /(accept|drop|reject)/ {print "nft HTTP rule verdict:", $NF}'
fi
