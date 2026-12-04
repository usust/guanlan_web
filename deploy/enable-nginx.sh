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

work=$(mktemp -d "$(dirname "$target")/.guanlan_web.XXXXXX")
trap 'rm -rf "$work"' EXIT
candidate=$work/site
cat > "$candidate"
chmod 0644 "$candidate"

created=false
if ! cmp -s "$candidate" "$target"; then
    listeners=$(ss -H -ltn "sport = :$port")
    if [ -n "$listeners" ]; then
        echo "TCP $port already has a listener. Cannot move Guanlan there." >&2
        exit 1
    fi
    if [ -e "$target" ] || [ -L "$target" ]; then
        # Only replace our own regular file, and only when the listen port changed.
        sed -E "s/^    listen [0-9]+;/    listen $port;/" "$target" > "$work/normalized"
        if [ -L "$target" ] || ! cmp -s "$work/normalized" "$candidate"; then
            echo "Existing $target contains local changes. Leaving it in place." >&2
            exit 1
        fi
        cp -p "$target" "$work/previous"
        mv "$candidate" "$target"
    else
        ln "$candidate" "$target"
        created=true
    fi
fi

reload_site() {
    nginx -t && nginx -s reload || return 1
    for attempt in 1 2 3 4 5; do
        if ss -H -ltn "sport = :$port" | grep -q .; then return 0; fi
        sleep 1
    done
    return 1
}

if ! reload_site; then
    if [ -f "$work/previous" ]; then mv "$work/previous" "$target"; fi
    if [ "$created" = true ]; then rm -f "$target"; fi
    nginx -t && nginx -s reload
    exit 1
fi

echo "Enabled Guanlan site at $target on TCP $port"
ss -H -ltn "sport = :$port" | awk '{ print "HTTP listener:", $4 }'
if command -v ip >/dev/null; then
    if ip -o -4 addr show | grep -Fq ' 38.175.207.19/'; then
        echo 'Public IPv4 is assigned to the server.'
    else
        echo 'Public IPv4 is not assigned to a server interface.'
    fi
fi
printf '%s\n' "${SSH_CONNECTION:-}" | awk 'NF == 4 {print "Server-side SSH port:", $4}'
if command -v ufw >/dev/null; then
    LC_ALL=C ufw status | awk -v port="$port" '/^Status:/ || $1 == port || $1 == port "/tcp" {print "ufw:", $0}'
fi
if command -v iptables >/dev/null; then
    iptables -S INPUT | awk -v port="$port" '/^-P INPUT/ {print "IPv4 input policy:", $3} index($0, "--dport " port " ") && / -j (ACCEPT|DROP|REJECT)/ {print "HTTP rule target:", $NF}'
fi
if command -v nft >/dev/null; then
    nft list ruleset | awk -v port="$port" '/hook input / && /policy / {print "nft input policy:", $(NF-1), $NF} index($0, "tcp dport " port " ") && /(accept|drop|reject)/ {print "nft HTTP rule verdict:", $NF}'
fi
