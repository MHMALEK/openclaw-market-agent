#!/usr/bin/env node
// Prints the user_id / chat_id of anyone who has recently DM'd the bot, by
// calling Telegram getUpdates. Reads the token from TELEGRAM_BOT_TOKEN so the
// secret never appears in argv or shell history. Used by `./setup.sh whoami`.

const token = process.env.TELEGRAM_BOT_TOKEN;
if (!token) {
  console.error("TELEGRAM_BOT_TOKEN is not set.");
  process.exit(1);
}

const res = await fetch(`https://api.telegram.org/bot${token}/getUpdates`);
const data = await res.json();
if (!data.ok) {
  console.error(`Telegram error: ${data.description || "unknown"}`);
  process.exit(1);
}

const seen = new Set();
for (const u of data.result || []) {
  const m = u.message || u.edited_message || u.channel_post;
  if (!m) continue;
  const from = m.from || {};
  const chat = m.chat || {};
  const key = `${from.id}:${chat.id}`;
  if (seen.has(key)) continue;
  seen.add(key);
  const name = `${from.first_name || ""} @${from.username || "?"}`.trim();
  console.log(`user_id=${from.id}  chat_id=${chat.id}  (${name})`);
}

if (seen.size === 0) {
  console.log("No recent messages. DM your bot once, then run this again.");
  console.log("Put your user_id into TELEGRAM_CHAT_ID in .env.");
}
