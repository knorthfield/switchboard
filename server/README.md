# Switchboard server

The self-hosted stack for Switchboard: one Linux host, one domain.

| Service | Purpose |
|---|---|
| Synapse | Matrix homeserver |
| PostgreSQL | Database of Synapse |
| LiveKit | Media server for calls |
| lk-jwt-service | Changes a Matrix OpenID token into a LiveKit token |
| Caddy | TLS, the `.well-known` files, and the proxy to the other services |

Not included yet: Sygnal (push, phase 6) and TURN. LiveKit has a built-in TURN server for networks
that block UDP; it needs a second domain and certificate.

## Production (Docker Compose)

**This path is not tested.** The development machine cannot run Docker. Test it on a Linux host
before you rely on it. The development stack below uses the same Synapse settings
(`config/homeserver.yaml`) and it works.

1. Point the DNS record of the domain to the host. Open TCP 80, 443 and 7881, and UDP 50100 to 50200.
2. `cp .env.example .env`, then fill in `.env`.
3. `./init.sh` makes `generated/` (configuration files and the homeserver signing key). Keep a
   backup of `generated/signing.key`.
4. `docker compose up -d`
5. Make a user:
   `docker compose exec synapse register_new_matrix_user -c /config/homeserver.yaml http://localhost:8008`

Federation and open registration are off.

A room needs the permission for each member to send the event `org.matrix.msc3401.call.member`
before its members can start a call. Element sets this permission when it makes a room.

## Development (native, macOS)

Needs Homebrew with `livekit`, `caddy`, `python@3.13` and `rustup`.

```sh
cd dev
./setup.sh            # one time; builds Synapse and lk-jwt-service into dev/.run
./start.sh
./make-test-data.sh   # one time for a new database
./stop.sh
```

| Address | Service |
|---|---|
| `http://localhost:8008` | Synapse (server name `localhost`, SQLite) |
| `http://localhost:8080` | Element Web, the second client for tests |
| `ws://localhost:7880` | LiveKit |
| `http://localhost:8081` | lk-jwt-service |
| `https://localhost:8448` | Synapse through Caddy, for the OpenID check of lk-jwt-service |

Test users: `switchboard` / `switchboard-dev` and `element` / `element-dev`. Both are in the room
`#general:localhost`. The secrets in `dev/` are for local use only.

Run the app tests against this stack with `TEST_RUNNER_SWITCHBOARD_DEV_SERVER=1 ./test.sh`.
