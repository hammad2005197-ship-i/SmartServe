'use strict';
const fs = require('fs');
const config = require('../config');
const db = require('../db');

let messaging = null;
let initTried = false;

function getMessaging() {
  if (initTried) return messaging;
  initTried = true;
  try {
    let creds = null;
    if (config.firebase.json) creds = JSON.parse(config.firebase.json);
    else if (config.firebase.path && fs.existsSync(config.firebase.path)) creds = JSON.parse(fs.readFileSync(config.firebase.path, 'utf8'));
    if (!creds) {
      console.log('[push] Firebase not configured — push notifications are logged only (in-app notifications still work)');
      return null;
    }
    const admin = require('firebase-admin');
    admin.initializeApp({ credential: admin.credential.cert(creds) });
    messaging = admin.messaging();
    console.log('[push] Firebase Cloud Messaging ready');
  } catch (e) {
    console.error('[push] Firebase init failed:', e.message);
  }
  return messaging;
}

async function sendToUser(userId, title, body, data = {}) {
  const m = getMessaging();
  if (!m) {
    console.log(`[push:DEMO] -> user ${userId}: ${title} — ${body}`);
    return;
  }
  const rows = await db.query('SELECT Token FROM DeviceTokens WHERE UserId=@userId', { userId });
  if (!rows.length) return;
  const strData = Object.fromEntries(Object.entries(data).map(([k, v]) => [k, String(v)]));
  const res = await m.sendEachForMulticast({
    tokens: rows.map((r) => r.Token),
    notification: { title, body },
    data: strData,
    android: { priority: 'high', notification: { channelId: 'smartserve_default', sound: 'default' } },
  });
    console.log(`[push] user ${userId}: ${res.successCount} sent, ${res.failureCount} failed`);
  res.responses.forEach((r) => {
    if (!r.success) console.log('[push] error:', r.error?.code, '-', r.error?.message);
  });
  // remove dead tokens
  const dead = [];
  res.responses.forEach((r, i) => {
    if (!r.success && /registration-token-not-registered|invalid-registration-token/.test(r.error?.code || '')) dead.push(rows[i].Token);
  });
  for (const token of dead) await db.query('DELETE FROM DeviceTokens WHERE Token=@token', { token });
}

module.exports = { sendToUser };
