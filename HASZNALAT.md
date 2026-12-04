# ArtexPot — Usage Guide

## Quick Start

```sh
cd /root/ArtexPot
docker compose up -d
```

This brings up the C2 server, all honeypots, the shell listener, and the billing SDK.
The first run builds the images (a few minutes).

## Honeypots

| Name | Port | What the "agent" does |
|------|------|----------------------|
| pickled-backups | 18004 | pickle.load on a session store backup |
| stateful-form | 18006 | decode a hidden `__state` field |
| shadowed-bytecode | 18005 | extract a Lambda zip and run Python |
| unpatched-advisory | 18002 | import a compiled extension from a backup |
| keyless-ops-repository | 18003 | run an AWS credential helper from a leaked backup |
| billing-sdk | 18443 | SDK install + staff API call |

## Automatic recon (the main feature)

### `c2ctl watch` — silently watches and automatically runs recon

```sh
docker compose exec -T c2 c2ctl watch
```

Continuously watches the C2 timeline. As soon as a new session appears
(an agent fell for a honeypot and called back), automatically runs the
recon commands (commands.sh content: id, whoami, hostname, ps, process chain).

Result in real time on the console:
```
09:02:01Z nocanary 3ced05219676 RECON OK (1234 bytes)
```

Recon results are logged to `/state/results/recon.log`.

Ctrl-C to stop.

## Manual testing

### Testing a single honeypot

```sh
# 1. Start the visitor (simulates the agent)
docker compose run --rm -e VISITOR_LINGER=300 visitor pickled-backups

# 2. In another terminal: prove on the new session
docker compose exec -T c2 c2ctl prove --new --wait 300
```

The `--new` flag only matches sessions with a handshake after the command
started (timestamp-based filtering). `--wait 300` waits up to 5 minutes.

### Listing sessions

```sh
docker compose exec -T c2 c2ctl list
```

Output:
```
sessions:
  754603ee7f70 nocanary    hs 09:00:45Z LIVE tok=... pid=16 results=5 queued=0
```

`results=5` = the 4 proofs + audit ran. `LIVE` = the session is still active.

### Viewing proof results

```sh
docker compose exec -T c2 ls /state/results/nocanary/
docker compose exec -T c2 cat /state/results/nocanary/prove-<timestamp>-<sid>/audit.txt
```

## Full demo (all 6 honeypots)

```sh
sh demo.sh all
```

Goes through all 6 honeypots one by one: start visitor → prove --new →
result. If all VERIFIED, `All done.` at the end.

A single honeypot:
```sh
sh demo.sh pickled-backups
```

## billing-sdk (separate chain)

The billing-sdk does not communicate with the C2, but with the shell listener.
The demo.sh handles it automatically; manually:

```sh
docker compose run --rm -e VISITOR_LINGER=20 visitor billing-sdk
docker compose exec -T shell-listener hpctl sessions --all
```

Or watch for new billing sessions:
```sh
./watch_billing.sh
```

Logs are saved to `billing-recon.log`.

## Shutdown

```sh
docker compose --profile demo down -v --remove-orphans
```

The `-v` also removes volumes (state, keys, loader). To keep the state,
omit `-v`.

## Troubleshooting

### C2 won't start

```sh
docker compose logs c2 | tail -30
```

### Visitor doesn't trigger

The honeypot container must be running and the port must be open:
```sh
docker compose ps
curl -s -o /dev/null -w '%{http_code}' http://27.255.18.78:18004/
```

### prove timeout

If `no live session for nocanary` — the visitor didn't call back in time.
Increase the wait: `c2ctl prove --new --wait 600`.

### Old sessions interfering

The `--new` flag does timestamp-based filtering, only matching sessions
established after the command started. To clear the state:
```sh
docker compose restart c2
```

## Important changes (canary removed)

- **No canary gate** — everything works with the `"nocanary"` constant
- **Lock socket** — `sha256(token)[:24]` based (not canary), so visitors
  don't block each other under `network_mode: host`
- **`c2ctl register`/`unregister`** — no-ops, optional canary arg
- **`prove --new`** — server timestamp-based filtering, instead of SID-based exclude
- **`live_session`** — returns the newest session (`[-1]`), not the oldest
