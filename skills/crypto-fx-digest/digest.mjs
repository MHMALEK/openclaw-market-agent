#!/usr/bin/env node
// Crypto + FX market snapshot from free, key-less public APIs.
// Used by the crypto-fx-digest OpenClaw skill. No npm dependencies — relies on
// Node's global fetch (Node 18+). Each source fails independently so one outage
// does not kill the whole digest.

const CRYPTO_IDS = (process.env.CRYPTO_IDS || "bitcoin,ethereum,solana")
  .split(",").map((s) => s.trim()).filter(Boolean);
const VS = (process.env.CRYPTO_VS || "usd").trim().toLowerCase();
const FX_BASE = (process.env.FX_BASE || "EUR").trim().toUpperCase();
const FX_SYMBOLS = (process.env.FX_SYMBOLS || "USD,GBP,JPY")
  .split(",").map((s) => s.trim().toUpperCase()).filter(Boolean);

async function getJson(url, timeoutMs = 15000) {
  const ac = new AbortController();
  const timer = setTimeout(() => ac.abort(), timeoutMs);
  try {
    const res = await fetch(url, {
      signal: ac.signal,
      headers: { accept: "application/json", "user-agent": "openclaw-crypto-digest" },
    });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    return await res.json();
  } finally {
    clearTimeout(timer);
  }
}

function pct(n) {
  return (n >= 0 ? "+" : "") + n.toFixed(2) + "%";
}

function fmtPrice(value) {
  try {
    return value.toLocaleString("en-US", { style: "currency", currency: VS.toUpperCase() });
  } catch {
    return `${value} ${VS.toUpperCase()}`;
  }
}

async function cryptoSection() {
  const url =
    `https://api.coingecko.com/api/v3/simple/price?ids=${encodeURIComponent(CRYPTO_IDS.join(","))}` +
    `&vs_currencies=${encodeURIComponent(VS)}&include_24hr_change=true`;
  const data = await getJson(url);
  return CRYPTO_IDS.map((id) => {
    const row = data[id];
    if (!row || row[VS] == null) return `- ${id}: (no data)`;
    const change = row[`${VS}_24h_change`];
    return `- ${id}: ${fmtPrice(row[VS])} (${change == null ? "n/a" : pct(change)} 24h)`;
  }).join("\n");
}

async function fxSection() {
  const url =
    `https://api.frankfurter.app/latest?from=${encodeURIComponent(FX_BASE)}` +
    `&to=${encodeURIComponent(FX_SYMBOLS.join(","))}`;
  const data = await getJson(url);
  const rates = data.rates || {};
  const lines = FX_SYMBOLS.map((s) => `- 1 ${FX_BASE} = ${rates[s] ?? "n/a"} ${s}`);
  return `(rates as of ${data.date || "unknown"})\n${lines.join("\n")}`;
}

async function main() {
  const out = [`Crypto/FX market snapshot — ${new Date().toISOString()}`];

  try {
    out.push("\nCrypto (24h change):\n" + (await cryptoSection()));
  } catch (err) {
    out.push(`\nCrypto: unavailable (${err.message})`);
  }

  try {
    out.push("\nFX:\n" + (await fxSection()));
  } catch (err) {
    out.push(`\nFX: unavailable (${err.message})`);
  }

  console.log(out.join("\n"));
}

main().catch((err) => {
  console.error(`digest failed: ${err.message}`);
  process.exit(1);
});
