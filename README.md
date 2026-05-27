# OpenClaw Crypto/FX Daily Digest

A self-hosted [OpenClaw](https://github.com/openclaw/openclaw) agent that fetches a
crypto + FX market snapshot once a day, has an LLM (via OpenRouter) write a concise
briefing, and delivers it to your personal Telegram bot. Everything runs in Docker —
**nothing is installed on the host**.

## How it works

```
cron (08:00 daily)  ->  isolated agent turn  ->  crypto-fx-digest skill
                                                   └─ node digest.mjs (CoinGecko + Frankfurter)
                                              ->  LLM writes the briefing
                                              ->  announce to your Telegram bot
```

- **Gateway** (`openclaw-gateway`): the OpenClaw daemon. Port published to
  `127.0.0.1` only.
- **CLI** (`openclaw-cli`): post-start helper for `cron`/`config`/`message` commands.
- **Skill** (`skills/crypto-fx-digest/`): `SKILL.md` instructions + `digest.mjs`
  data collector. Mounted read-only.

## Prerequisites

- Docker Desktop / Docker Engine + Compose v2.
- A **personal** OpenRouter API key — https://openrouter.ai/keys (not a work key).
- A **dedicated** Telegram bot token from [@BotFather](https://t.me/BotFather).

## Setup

```bash
cp .env.example .env
# Fill in OPENROUTER_API_KEY and TELEGRAM_BOT_TOKEN.

./setup.sh up        # generates a gateway token, starts the gateway, waits for healthy
# DM your new bot once (send it anything).
./setup.sh whoami    # prints your numeric Telegram user_id
# Put that id into TELEGRAM_CHAT_ID in .env
./setup.sh wire      # locks the bot to you + schedules the daily digest
./setup.sh test      # prints the job id; run it once to verify delivery
```

To run the job immediately and watch it complete:

```bash
docker compose run --rm --no-deps openclaw-cli cron run <jobId> --wait
```

## Customizing

Edit `.env`, then `./setup.sh down && ./setup.sh up` (and `./setup.sh wire` if the
schedule changed):

| Variable      | Meaning                                         | Example                     |
| ------------- | ----------------------------------------------- | --------------------------- |
| `CRYPTO_IDS`  | CoinGecko coin ids (comma-separated)            | `bitcoin,ethereum,solana`   |
| `CRYPTO_VS`   | Fiat to price crypto in                         | `usd`                       |
| `FX_BASE`     | Base currency for FX                            | `EUR`                       |
| `FX_SYMBOLS`  | FX quote currencies                             | `USD,GBP,JPY`               |
| `DIGEST_CRON` | Schedule (cron, in `OPENCLAW_TZ`)               | `"0 8 * * *"`               |
| `OPENCLAW_TZ` | Timezone for schedule + timestamps              | `Europe/Amsterdam`          |

Pin a specific LLM instead of `openrouter/auto`:

```bash
docker compose run --rm --no-deps openclaw-cli models set openrouter/<provider>/<model>
```

## Security notes (this is a work laptop)

- **Isolated:** runs only in Docker from the pinned `ghcr.io/openclaw/openclaw`
  image; the host has no OpenClaw install. Only `./state`, `./auth-secrets`, and the
  read-only `./skills` dir are mounted — no other host paths, no Docker socket.
- **Localhost-only dashboard:** the gateway port is published to `127.0.0.1`, not the
  LAN, and is protected by `OPENCLAW_GATEWAY_TOKEN`.
- **Locked bot:** `./setup.sh wire` sets `dmPolicy: "allowlist"` with only your user
  id; groups are disabled. No one else can command the agent.
- **Least privilege:** the scheduled job runs with `--tools exec` only (enough to run
  the digest script) and a single-skill allowlist. `NET_RAW`/`NET_ADMIN` are dropped
  and `no-new-privileges` is set.
- **No work credentials:** use a personal OpenRouter key and a dedicated bot. Do not
  wire in work Slack/email/WhatsApp accounts.
- Secrets live in `.env` (gitignored). The digest's data sources (CoinGecko,
  Frankfurter) need no API keys.

## Troubleshooting

- `./setup.sh logs` — follow gateway logs.
- `./setup.sh status` — gateway + cron status.
- Telegram `getMe returned 401` → bad `TELEGRAM_BOT_TOKEN`.
- Bot does not deliver → confirm `TELEGRAM_CHAT_ID` is your numeric id and you DM'd
  the bot at least once; re-run `./setup.sh wire`.
- Permission errors on `state/` (Linux hosts) → `sudo chown -R 1000:1000 state auth-secrets`.
