#!/bin/zsh
# Installs the development server stack in server/dev/.run (not in git). Safe to run again.
# Needs Homebrew: livekit, caddy, python@3.13, rustup.
set -euo pipefail
cd "${0:A:h}"
export PATH="/opt/homebrew/opt/rustup/bin:/opt/homebrew/bin:$PATH"

SYNAPSE_VERSION=1.166.0
LK_JWT_VERSION=v0.10.0
ELEMENT_WEB_VERSION=v1.12.36

run=$PWD/.run
mkdir -p $run/synapse $run/logs

# Synapse. PyPI has no macOS wheel, so pip builds it (needs Rust).
if [[ ! -x $run/venv/bin/synapse_homeserver ]]; then
  python3.13 -m venv $run/venv
  $run/venv/bin/pip install --quiet "matrix-synapse==$SYNAPSE_VERSION"
fi

# lk-jwt-service. The releases have Linux binaries only.
if [[ ! -x $run/lk-jwt/bin/lk-jwt-service ]]; then
  cargo install --quiet --git https://github.com/element-hq/lk-jwt-service \
    --tag $LK_JWT_VERSION --root $run/lk-jwt lk-jwt-service
fi

# Element Web: the second client for tests. It includes Element Call.
if [[ ! -d $run/element ]]; then
  curl -sL "https://github.com/element-hq/element-web/releases/download/$ELEMENT_WEB_VERSION/element-$ELEMENT_WEB_VERSION.tar.gz" |
    tar -xz -C $run
  mv $run/element-$ELEMENT_WEB_VERSION $run/element
fi
cp element-config.json $run/element/config.json

# Synapse settings for this installation. The secrets are for local development only.
cat > $run/synapse/dev.yaml <<YAML
server_name: localhost
public_baseurl: http://localhost:8008/
pid_file: $run/synapse/homeserver.pid
listeners:
  - port: 8008
    bind_addresses: ["127.0.0.1"]
    type: http
    tls: false
    resources:
      - names: [client, openid]
database:
  name: sqlite3
  args:
    database: $run/synapse/homeserver.db
media_store_path: $run/synapse/media_store
signing_key_path: $run/synapse/signing.key
log_config: $run/synapse/log.yaml
registration_shared_secret: dev-registration-secret
macaroon_secret_key: dev-macaroon-secret
form_secret: dev-form-secret
matrix_rtc:
  transports:
    - type: livekit
      livekit_service_url: http://localhost:8081
# The tests sign in many times. The default limit is 5 sign-ins, then one each 5 minutes.
rc_login:
  address: {per_second: 10, burst_count: 100}
  account: {per_second: 10, burst_count: 100}
YAML

cat > $run/synapse/log.yaml <<YAML
version: 1
formatters:
  precise:
    format: '%(asctime)s %(name)s %(levelname)s %(message)s'
handlers:
  file:
    class: logging.FileHandler
    formatter: precise
    filename: $run/logs/synapse.log
root:
  level: WARNING
  handlers: [file]
YAML

$run/venv/bin/synapse_homeserver -c ../config/homeserver.yaml -c $run/synapse/dev.yaml --generate-keys

cat > $run/livekit.yaml <<YAML
port: 7880
bind_addresses: ["127.0.0.1"]
rtc:
  tcp_port: 7881
  port_range_start: 50100
  port_range_end: 50200
  use_external_ip: false
  node_ip: 127.0.0.1
keys:
  devkey: dev-livekit-secret-of-32-characters
room:
  auto_create: false
webhook:
  api_key: devkey
  urls:
    - http://localhost:8081/sfu_webhook
YAML

echo "Setup complete. Run ./start.sh, then ./make-test-data.sh one time."
