#!/usr/bin/env bash
# Orchestrates the Dockerized OpenClaw crypto/FX digest.
# Usage:
#   ./setup.sh up       Generate token, start the gateway container, wait until healthy.
#   ./setup.sh whoami   Print the Telegram user_id/chat_id of whoever DM'd the bot.
#   ./setup.sh wire      Lock the bot to TELEGRAM_CHAT_ID and schedule the daily digest.
#   ./setup.sh test     Run the digest job right now and wait for delivery.
#   ./setup.sh logs     Follow the gateway logs.
#   ./setup.sh status   Show gateway + cron status.
#   ./setup.sh down     Stop the containers.
set -euo pipefail
cd "$(dirname "$0")"

# Resolve `docker compose` (v2) vs legacy `docker-compose`.
if docker compose version >/dev/null 2>&1; then
  DC=(docker compose)
elif command -v docker-compose >/dev/null 2>&1; then
  DC=(docker-compose)
else
  echo "ERROR: Docker Compose not found. Install Docker Desktop." >&2
  exit 1
fi

require_env_file() {
  if [[ ! -f .env ]]; then
    echo "ERROR: .env not found. Run: cp .env.example .env  then fill it in." >&2
    exit 1
  fi
}

# Read a single key from .env without executing the file (handles quoted values).
getenv() {
  grep -E "^$1=" .env 2>/dev/null | tail -1 | cut -d= -f2- \
    | sed -e 's/^"//' -e "s/^'//" -e 's/"$//' -e "s/'$//"
}

cli() { "${DC[@]}" run --rm --no-deps "$@"; }

cmd_up() {
  require_env_file
  mkdir -p state auth-secrets
  cp -f telegram-updates.mjs state/telegram-updates.mjs

  # Seed the live config once; never clobber an existing one.
  if [[ ! -f state/openclaw.json ]]; then
    cp openclaw.json state/openclaw.json
    echo "Seeded state/openclaw.json from template."
  fi

  # Generate a gateway token if the user left it blank.
  if [[ -z "$(getenv OPENCLAW_GATEWAY_TOKEN)" ]]; then
    local token
    token="$(openssl rand -hex 32)"
    if grep -qE '^OPENCLAW_GATEWAY_TOKEN=' .env; then
      sed -i.bak "s|^OPENCLAW_GATEWAY_TOKEN=.*|OPENCLAW_GATEWAY_TOKEN=${token}|" .env && rm -f .env.bak
    else
      printf '\nOPENCLAW_GATEWAY_TOKEN=%s\n' "$token" >> .env
    fi
    echo "Generated OPENCLAW_GATEWAY_TOKEN in .env."
  fi

  if [[ -z "$(getenv OPENROUTER_API_KEY)" ]]; then
    echo "WARNING: OPENROUTER_API_KEY is empty in .env — the agent cannot run until it is set." >&2
  fi
  if [[ -z "$(getenv TELEGRAM_BOT_TOKEN)" ]]; then
    echo "WARNING: TELEGRAM_BOT_TOKEN is empty in .env — Telegram will not connect until it is set." >&2
  fi

  echo "Pulling image and starting the gateway..."
  "${DC[@]}" pull openclaw-gateway
  "${DC[@]}" up -d openclaw-gateway

  echo -n "Waiting for the gateway to become healthy"
  for _ in $(seq 1 30); do
    if "${DC[@]}" exec -T openclaw-gateway node -e \
      "fetch('http://127.0.0.1:18789/healthz').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))" \
      >/dev/null 2>&1; then
      echo " — healthy."
      break
    fi
    echo -n "."
    sleep 2
  done

  local port; port="$(getenv OPENCLAW_GATEWAY_PORT)"; port="${port:-18789}"
  cat <<EOF

Gateway is up. Next steps:
  1. Dashboard:  http://127.0.0.1:${port}/  (paste OPENCLAW_GATEWAY_TOKEN from .env)
  2. DM your Telegram bot once (send it any message).
  3. Find your numeric id:   ./setup.sh whoami
  4. Put that id into TELEGRAM_CHAT_ID in .env
  5. Lock the bot + schedule the digest:   ./setup.sh wire
EOF
}

cmd_whoami() {
  require_env_file
  cp -f telegram-updates.mjs state/telegram-updates.mjs
  cli --entrypoint node openclaw-cli /home/node/.openclaw/telegram-updates.mjs
}

cmd_wire() {
  require_env_file
  local chat_id tz cron
  chat_id="$(getenv TELEGRAM_CHAT_ID)"
  tz="$(getenv OPENCLAW_TZ)"; tz="${tz:-Europe/Amsterdam}"
  cron="$(getenv DIGEST_CRON)"; cron="${cron:-0 8 * * *}"

  if [[ -z "$chat_id" ]]; then
    echo "ERROR: TELEGRAM_CHAT_ID is empty. Run ./setup.sh whoami and fill it in .env." >&2
    exit 1
  fi

  echo "Locking Telegram DMs to user ${chat_id}..."
  cli openclaw-cli config set --batch-json \
    "[{\"path\":\"channels.telegram.dmPolicy\",\"value\":\"allowlist\"},{\"path\":\"channels.telegram.allowFrom\",\"value\":[\"${chat_id}\"]}]"

  if [[ -f state/.digest-wired ]]; then
    echo "A digest job was already scheduled (marker state/.digest-wired exists)."
    echo "Inspect with ./setup.sh status; to replace it, remove the job id then delete state/.digest-wired."
    return 0
  fi

  echo "Scheduling daily digest ('${cron}' ${tz}) -> Telegram ${chat_id}..."
  cli openclaw-cli cron add \
    --name "crypto-fx-digest" \
    --cron "$cron" \
    --tz "$tz" \
    --session isolated \
    --tools exec \
    --message "Use the crypto-fx-digest skill to produce today's market briefing." \
    --announce \
    --channel telegram \
    --to "$chat_id"
  touch state/.digest-wired
  echo "Done. Test it now with: ./setup.sh test"
}

cmd_test() {
  echo "Listing cron jobs (find the crypto-fx-digest id):"
  cli openclaw-cli cron list
  echo
  echo "Run it now with:  ${DC[*]} run --rm --no-deps openclaw-cli cron run <jobId> --wait"
}

cmd_logs()   { "${DC[@]}" logs -f openclaw-gateway; }
cmd_status() { cli openclaw-cli status || true; cli openclaw-cli cron list || true; }
cmd_down()   { "${DC[@]}" down; }

case "${1:-up}" in
  up)     cmd_up ;;
  whoami) cmd_whoami ;;
  wire)   cmd_wire ;;
  test)   cmd_test ;;
  logs)   cmd_logs ;;
  status) cmd_status ;;
  down)   cmd_down ;;
  *) echo "Usage: ./setup.sh {up|whoami|wire|test|logs|status|down}" >&2; exit 1 ;;
esac
