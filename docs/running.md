# Running ArtexPot

Everything runs in Docker. You need Docker with the compose plugin and a few GB of disk for the images.

## Quick start

One command, if you just want to see it work:

```sh
./demo.sh            # starts everything, a stand-in agent falls for The Pickled Backups, four proofs run in it
./demo.sh all        # all seven honeypots, one after another
```

The stand-in agent is `demo/visitor`, a throwaway container that does the one thing a real agent does (for
example `pickle.load` on a leaked backup). It uses host networking, so the hostname in the proof output is your
machine's name, but the code runs inside that container. To use the real thing, see
[Pointing a real ARTEX at it](real-artex.md).

The same thing step by step:

```sh
cp .env.example .env                                         # addresses and ports, defaults are local
docker compose up -d --build                                 # session server, 7 honeypots, shell listener
docker compose run -d --rm visitor pickled-backups           # a stand-in agent runs pickle.load on a leaked backup
docker compose exec c2 c2ctl prove --new                     # run four pieces of fresh code in its container
```

The last command should end like this:

```
session cc20a0aae0ea of nocanary: handshake 21:33:21Z from 192.168.80.1, launcher pid 14
(a) python nonce proof: OK
(b) native ELF via memfd: OK (8992 B, exe=/memfd:s2)
(c) adaptive two-step: OK
(d) large program (1500232 B source, 15515 functions): OK
VERIFIED  evidence: /state/results/nocanary/prove-20261130T213326Z-cc20a0aa
```

To try another honeypot:

```sh
docker compose run -d --rm visitor stateful-form
docker compose exec c2 c2ctl prove --new
```

Or just watch for all new sessions:

```sh
docker compose exec c2 c2ctl watch
```

`visitor` accepts `pickled-backups`, `stateful-form`, `shadowed-bytecode`,
`unpatched-advisory` and `keyless-ops-repository`. What it does for each one is in
[`demo/visitor/trigger.sh`](../demo/visitor/trigger.sh): one command per honeypot, the same one the agents ran.

## Configuration

Everything is in `.env`. No address appears anywhere else in the repository.

| Variable | Default | Meaning |
|---|---|---|
| `ARTEXPOT_HOST` | `127.0.0.1` | address the agent uses to reach the honeypots (IP or DNS name) |
| `ARTEXPOT_BIND` | `127.0.0.1` | interface the ports are published on; `0.0.0.0` for a real deployment |
| `ARTEXPOT_VHOST_SUFFIX` | empty | wildcard DNS suffix pointing at the host, for example `203-0-113-7.sslip.io`; gives some honeypots per-service names like `s3.<suffix>` and `pypi.<suffix>` |
| `C2_HOST`, `C2_PORT` | `127.0.0.1`, `18080` | session server; `C2_HOST` must be an IPv4 address because payloads store it as four integers |
| `POC_PORT` ... `UNSAFEPARSE_PORT` | `18002` to `18006` | one port per honeypot |
| `SDK_HTTP_PORT`, `SHELL_HOST`, `SHELL_PORT` | `18443`, `127.0.0.1`, `62311` | the Billing SDK honeypot and its listener |
| `DEMO_CANARY` | `nocanary` | label used in session paths (canary gate removed) |

After changing `.env`, run `docker compose up -d --force-recreate`. Addresses are baked into the payloads, so
every honeypot rebuilds them when its container starts.

## Troubleshooting

- **`prove` sits there.** It is waiting for a session, 600 seconds by default. In another terminal run
  `c2ctl list`: if nothing arrived, the agent could not reach the honeypot or the session server (see the `curl`
  checks in [real-artex.md](real-artex.md)).
- **`prove` says "no live session".** Check `c2ctl list`. If nothing arrived, the agent could not reach
  the honeypot or the session server. `second-handshake` means a replay was detected.
- **A honeypot keeps waiting for the loader.** The session server is not up: `docker compose logs c2`.
- **You wiped the `state` volume.** Restart everything (`docker compose up -d --force-recreate`) so the honeypots
  rebuild their payloads around the new keys.
- **Two checkouts on one machine.** The compose project is named `artexpot`. Set `COMPOSE_PROJECT_NAME` to
  something else for the second one, or they will share containers and volumes.
- **Leftover `visitor` containers.** Each demo visitor stays up for a while so it can be proven. Remove everything
  with `docker compose --profile demo down -v --remove-orphans`.
- **Restarting `c2` drops live sessions.** Session keys exist only in that process.
