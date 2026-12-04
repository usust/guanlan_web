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
