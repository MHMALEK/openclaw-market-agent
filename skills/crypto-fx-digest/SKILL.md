---
name: crypto-fx-digest
description: "Fetch a crypto and FX market snapshot and write a concise briefing. Use for scheduled daily market digests and any 'crypto/FX digest' request."
metadata:
  openclaw:
    emoji: "📈"
    requires:
      bins: ["node"]
---

# Crypto / FX Digest

Produce a short market briefing suitable for a Telegram message.

## Steps

1. Run the data collector. It uses only free, key-less public APIs (CoinGecko, Frankfurter):

   ```bash
   node {baseDir}/digest.mjs
   ```

2. Turn its output into a concise digest:
   - One line per crypto asset: price and 24h change.
   - One line per FX pair.
   - End with a 1–2 sentence summary calling out the most notable moves (largest
     gainers/losers, anything unusual).
   - Keep it under ~12 lines, plain text.

## Rules

- Use **only** the numbers returned by the script. Never invent or estimate prices.
- If a section reports "unavailable", say so briefly and continue with the rest.
- Tracked assets are controlled by the `CRYPTO_IDS`, `CRYPTO_VS`, `FX_BASE`, and
  `FX_SYMBOLS` environment variables (set in the project `.env`).
