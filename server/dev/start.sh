#!/bin/zsh
# Starts the development server stack. Logs are in .run/logs.
set -euo pipefail
cd "${0:A:h}"
export PATH="/opt/homebrew/bin:$PATH"
export RUN=$PWD/.run
./stop.sh

start() { # name command...
  nohup "${@:2}" > $RUN/logs/$1.log 2>&1 &
  echo $! > $RUN/$1.pid
}

start synapse $RUN/venv/bin/synapse_homeserver -c ../config/homeserver.yaml -c $RUN/synapse/dev.yaml
start livekit livekit-server --config $RUN/livekit.yaml
LIVEKIT_URL=ws://localhost:7880 LIVEKIT_KEY=devkey LIVEKIT_SECRET=dev-livekit-secret-of-32-characters \
  LIVEKIT_JWT_BIND=127.0.0.1:8081 LIVEKIT_FULL_ACCESS_HOMESERVERS=localhost \
  LIVEKIT_INSECURE_SKIP_VERIFY_TLS=YES_I_KNOW_WHAT_I_AM_DOING \
  start lk-jwt $RUN/lk-jwt/bin/lk-jwt-service
XDG_DATA_HOME=$RUN/caddy start caddy caddy run --config Caddyfile

echo "Homeserver http://localhost:8008  Element Web http://localhost:8080"
