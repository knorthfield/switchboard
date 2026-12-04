#!/bin/zsh
# Makes the test users (switchboard, element) and the public room General with the two of them.
# The homeserver must be running. Run it one time for a new database.
set -euo pipefail
cd "${0:A:h}"
server=http://localhost:8008

for user in switchboard element; do
  .run/venv/bin/register_new_matrix_user --user $user --password "$user-dev" --no-admin \
    --shared-secret dev-registration-secret $server
done

# Prints the access token of a new session.
login() {
  curl -sf $server/_matrix/client/v3/login -d "{\"type\":\"m.login.password\",
    \"identifier\":{\"type\":\"m.id.user\",\"user\":\"$1\"},\"password\":\"$1-dev\"}" |
    sed -E 's/.*"access_token":"([^"]+)".*/\1/'
}
api() { # token, path, body
  curl -sf -H "Authorization: Bearer $1" $server/_matrix/client/v3/$2 -d "$3" > /dev/null
}

# Each member must have permission to send its call membership (a state event).
# Element makes rooms with this permission. Other clients must set it.
element=$(login element)
api $element createRoom '{"name":"General","preset":"public_chat","room_alias_name":"general",
  "power_level_content_override":{"events":{"org.matrix.msc3401.call.member":0}}}'
api $element logout '{}'

switchboard=$(login switchboard)
api $switchboard join/%23general:localhost '{}'
api $switchboard logout '{}'
echo "Made the users and the room #general:localhost."
