#!/bin/zsh
# Makes the two test users. The homeserver must be running.
cd "${0:A:h}"
for user in switchboard element; do
  .run/venv/bin/register_new_matrix_user --user $user --password "$user-dev" --no-admin \
    --shared-secret dev-registration-secret http://localhost:8008
done
