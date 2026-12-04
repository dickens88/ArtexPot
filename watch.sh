#!/bin/sh
# One command: bring up the stack, then silently watch for new sessions.
# As soon as an agent falls for a honeypot and callbacks, automatically
# run recon (commands.sh content) and log the result.
#
#   ./watch.sh          # bring up the stack and watch
#   ./watch.sh --no-up  # just watch (if the stack is already running)
#
# Ctrl-C: stops watching (the stack keeps running)
set -eu
cd "$(dirname "$0")"

[ -f .env ] || cp .env.example .env

if [ "${1:-}" != "--no-up" ]; then
    echo "==> bringing up the stack (first run: image build, a few minutes)"
    docker compose --profile demo build -q
    docker compose up -d
fi

echo "==> waiting for the C2 server"
i=0
until docker compose exec -T c2 c2ctl list >/dev/null 2>&1; do
    i=$((i + 1)); [ "$i" -gt 90 ] && { echo "C2 did not come up; see: docker compose logs c2"; exit 1; }
    sleep 2
done

echo "==> watching for new sessions — if a honeypot catches one, automatically running recon"
echo "    (Ctrl-C to stop; the stack keeps running)"
echo

exec docker compose exec -T c2 c2ctl watch
