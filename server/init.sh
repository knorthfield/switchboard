#!/bin/sh
# Makes the configuration files in generated/ from .env. Run it again after a change to .env.
set -eu
cd "$(dirname "$0")"
set -a; . ./.env; set +a
mkdir -p generated

# Synapse reads one file: the shared settings, then the settings of this installation.
{
  cat config/homeserver.yaml
  cat <<YAML

server_name: $DOMAIN
public_baseurl: https://$DOMAIN/
listeners:
  - port: 8008
    type: http
    tls: false
    x_forwarded: true
    resources:
      - names: [client, openid]
database:
  name: psycopg2
  args:
    user: synapse
    password: $POSTGRES_PASSWORD
    database: synapse
    host: postgres
    cp_min: 5
    cp_max: 10
media_store_path: /data/media_store
signing_key_path: /config/signing.key
registration_shared_secret: $SYNAPSE_REGISTRATION_SECRET
macaroon_secret_key: $SYNAPSE_MACAROON_SECRET
form_secret: $SYNAPSE_FORM_SECRET
matrix_rtc:
  transports:
    - type: livekit
      livekit_service_url: https://$DOMAIN/livekit/jwt
YAML
} > generated/homeserver.yaml

# The signing key identifies the homeserver. Keep it: make it one time only.
if [ ! -f generated/signing.key ]; then
  printf 'ed25519 a_%s %s\n' "$(openssl rand -hex 2)" "$(openssl rand -base64 32 | tr -d '=')" \
    > generated/signing.key
fi

cat > generated/livekit.yaml <<YAML
port: 7880
rtc:
  tcp_port: 7881
  port_range_start: 50100
  port_range_end: 50200
  use_external_ip: true
keys:
  $LIVEKIT_KEY: $LIVEKIT_SECRET
room:
  auto_create: false
webhook:
  api_key: $LIVEKIT_KEY
  urls:
    - http://lk-jwt:8080/sfu_webhook
YAML
echo "Made generated/. Now run: docker compose up -d"
