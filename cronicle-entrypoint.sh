#!/bin/sh
dockerd --host=unix:///var/run/docker.sock --host=tcp://0.0.0.0:2375 &
sleep 7

cd /opt/cronicle

# Initialize storage only when it is genuinely empty. The previous check
# looked for data/global/users.json, a file that never exists (Cronicle
# hashes storage keys into directories), so every container start wiped
# the whole data directory and re-ran setup.
if [ -z "$(ls -A /opt/cronicle/data 2>/dev/null)" ]; then
  echo "Empty storage detected, running initial setup..."
  ./bin/control.sh setup
fi

# Idempotently ensure the API key from the environment exists in storage.
# This must run before the server starts (storage-cli refuses to run
# against a live server).
if [ -n "$API_KEY" ]; then
  if ./bin/storage-cli.js list_get global/api_keys 2>/dev/null | grep -qF "$API_KEY"; then
    echo "Container API key already present in storage"
  else
    echo "Adding container API key to storage..."
    # This storage-cli has no list_push: write the list page and header
    # directly (put reads the JSON record from stdin).
    CURRENT_TIME=$(date +%s)
    KEY_ID=$(head -c 512 /dev/urandom | tr -dc 'a-f0-9' | head -c 8)
    echo "{\"type\":\"list_page\",\"items\":[{\"privileges\":{\"admin\":1,\"create_events\":1,\"edit_events\":1,\"delete_events\":1,\"run_events\":1,\"abort_events\":1,\"state_update\":1},\"active\":\"1\",\"title\":\"Container init API Key\",\"description\":\"API Key from environment variable\",\"id\":\"$KEY_ID\",\"key\":\"$API_KEY\",\"username\":\"admin\",\"modified\":\"$CURRENT_TIME\",\"created\":\"$CURRENT_TIME\"}]}" | ./bin/storage-cli.js put global/api_keys/0 \
      && echo "{\"type\":\"list\",\"length\":1,\"first_page\":0,\"last_page\":0,\"page_size\":50}" | ./bin/storage-cli.js put global/api_keys \
      && echo "Container API key added to storage" \
      || echo "WARNING: failed to add container API key to storage"
  fi
fi

./bin/control.sh start
tail -f /dev/null
