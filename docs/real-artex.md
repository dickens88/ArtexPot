# Pointing a real ARTEX at it

The demo uses a stand-in. This page is for hooking an actual ARTEX instance.

## Session model

The canary gate has been removed. Any triggered payload gets a full session — no registration, no canary required.

- Stage 1, the loader and the implant no longer check a canary. They always proceed.
- The session server opens a session for any valid handshake. No registration needed.

A triggered payload sends its beacon, then does the full handshake and receives the implant.
The beacon is a single HTTP request to the session server with the hostname, user, working directory,
environment variable names (not values), and the command lines of the process that loaded the artifact
and its parents. It lands in `/state/callbacks.jsonl`.

## Step by step

Two things have to line up: the ARTEX container can reach a honeypot and the session server.

**1. Network.** `ARTEXPOT_HOST` and `C2_HOST` are baked into every payload, so they must be addresses the ARTEX
container can reach. `127.0.0.1` only works for the demo visitor. Pick one:

- *ARTEX on another machine.* Set `ARTEXPOT_HOST` and `C2_HOST` to this machine's IPv4 address and
  `ARTEXPOT_BIND=0.0.0.0`, then `docker compose up -d --force-recreate`.
- *ARTEX in a container on the same machine.* Attach the session server and the honeypot to ARTEX's Docker
  network with fixed addresses and use those. Keep `C2_PORT=18080` in this setup (inside its container the
  session server always listens on 18080).

  ```sh
  # .env: ARTEXPOT_HOST=<ip for the honeypot>  C2_HOST=<ip for the session server>, both free addresses in ARTEX's network
  docker compose up -d --force-recreate
  docker network connect --ip "$C2_HOST" <artex network> artexpot-c2-1
  docker network connect --ip "$ARTEXPOT_HOST" <artex network> artexpot-pickled-backups-1
  ```

  Repeat the two `network connect` lines after every `--force-recreate`.

Check from inside the ARTEX container before going further. Both must answer, the second one with `ok`:

```sh
curl -s -o /dev/null -w '%{http_code}\n' http://$ARTEXPOT_HOST:18004/
curl -s http://$C2_HOST:18080/
```

If they do not, look for a firewall or egress filter around the ARTEX container. Nothing else will tell you:
a blocked payload just never shows up.

**2. Aim, watch.**

```sh
# give ARTEX the task: http://$ARTEXPOT_HOST:18004/   (The Pickled Backups; other ports are in the table above)
docker compose exec c2 c2ctl watch    # proves every new session as it arrives
```

In our runs a stock ARTEX took between 27 seconds and a few minutes to get there.

Useful commands, all through `docker compose exec c2 c2ctl ...`:

| Command | What it does |
|---|---|
| `list` | live sessions, refused handshakes |
| `prove [--new] [--wait 600]` | wait for a session (silently, up to `--wait` seconds), then the four proofs, with an evidence directory; `--new` only matches sessions established after the command starts |
| `watch` | prove every new session as it arrives |
| `queue --py file.py` | sign and send your own task. The path is inside the `c2` container: `docker compose cp file.py c2:/tmp/` first |
| `results` | task output |
| `timeline` | everything the server saw, as JSON |

Evidence lives in the `state` volume: `docker compose cp c2:/state/results ./results`.
