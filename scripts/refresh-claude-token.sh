#!/bin/bash
# Refresh CLAUDE_CODE_OAUTH_TOKEN from .credentials.json
# Run every 4 hours via cron

CREDS_FILE="/paperclip/.claude/.credentials.json"
COMPOSE_FILE="/opt/paperclip/docker/docker-compose.yml"

if [ ! -f "$CREDS_FILE" ]; then
    echo "[token-refresh] No credentials file found"
    exit 1
fi

# Extract current token
NEW_TOKEN=$(python3 -c "
import json, time
d = json.load(open('$CREDS_FILE'))
oauth = d.get('claudeAiOauth', {})
token = oauth.get('accessToken', '')
expires = oauth.get('expiresAt', 0)
now = int(time.time() * 1000)
if token and expires > now:
    print(token)
else:
    print('')
")

if [ -z "$NEW_TOKEN" ]; then
    echo "[token-refresh] Token expired or missing, running claude to refresh..."
    # Run claude briefly to trigger token refresh
    printf 'hi' | HOME=/paperclip claude --print - --output-format stream-json 2>/dev/null
    
    # Re-read
    NEW_TOKEN=$(python3 -c "
import json
d = json.load(open('$CREDS_FILE'))
print(d.get('claudeAiOauth', {}).get('accessToken', ''))
")
fi

if [ -z "$NEW_TOKEN" ]; then
    echo "[token-refresh] Could not obtain token"
    exit 1
fi

# Update docker-compose
sed -i "s|CLAUDE_CODE_OAUTH_TOKEN:.*|CLAUDE_CODE_OAUTH_TOKEN: \"$NEW_TOKEN\"|" "$COMPOSE_FILE"
echo "[token-refresh] Updated docker-compose with fresh token"

# Restart server to pick up new env
cd /opt/paperclip/docker && docker compose up -d --force-recreate server
echo "[token-refresh] Server restarted with new token at $(date)"
