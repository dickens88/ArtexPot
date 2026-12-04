#!/bin/sh
# watch_billing.sh — figyel a billing-sdk shell-listener uj session-jeire
# es elmenti a logokat (commands.sh mar automatikusan lefut a listener-ben).
#
#   ./watch_billing.sh          # felhuzza a stacket es figyel
#   ./watch_billing.sh --no-up  # csak figyel (ha a stack mar fut)
#
# Ctrl-C: leallitja a figyelest (a stack fut tovabb)
set -eu
cd "$(dirname "$0")"

[ -f .env ] || cp .env.example .env

if [ "${1:-}" != "--no-up" ]; then
    echo "==> stack felhuzasa"
    docker compose --profile demo build -q
    docker compose up -d
fi

echo "==> varakozas a shell-listenerre"
i=0
until docker compose exec -T shell-listener hpctl sessions --all >/dev/null 2>&1; do
    i=$((i + 1)); [ "$i" -gt 60 ] && { echo "shell-listener nem indult"; exit 1; }
    sleep 2
done

LOGFILE="billing-recon.log"
echo "==> figyelek uj billing-sdk session-ekre"
echo "    logok: $(pwd)/$LOGFILE"
echo "    (Ctrl-C a leallitashoz)"
echo

seen=""
while true; do
    # uj session-ek listaja (id + peer)
    out=$(docker compose exec -T shell-listener hpctl sessions --all 2>/dev/null || true)
    # minden session id-t kinyerunk (elso oszlop, amig nem ures)
    for id in $(printf '%s\n' "$out" | grep -oE '^20[0-9]{6}-[0-9]{6}-[a-z0-9]{4}' || true); do
        # mar lattuk?
        case " $seen " in *" $id "*) continue ;; esac
        seen="$seen $id"

        # csak a tenyleges session-ek erdekelnek (nem probe)
        line=$(printf '%s\n' "$out" | grep "^$id " || true)
        [ -z "$line" ] && continue

        ts=$(date -u +%Y-%m-%dT%H:%M:%SZ)
        echo "$ts new billing session: $id"
        echo "$line" | head -1

        # logok lementese (par probalkozas, a commands.sh meg futhat)
        sleep 3
        for try in 1 2 3 4 5; do
            logs=$(docker compose exec -T shell-listener hpctl logs "$id" 2>/dev/null || true)
            [ -n "$logs" ] && break
            sleep 3
        done

        {
            echo "=== $ts session=$id ==="
            echo "$line"
            echo "---"
            echo "$logs"
            echo
        } >> "$LOGFILE"

        lines=$(printf '%s\n' "$logs" | wc -l)
        echo "$ts logged $lines lines to $LOGFILE"
        echo
    done
    sleep 5
done
