'use strict';

/** Rounds to 2 decimals using integer paisa math to avoid floating point drift. */
function round2(n) {
  return Math.round(Number(n) * 100) / 100;
}

/**
 * Splits an order amount between the platform and the provider.
 * Example: 10,000 at 10% -> commission 1,000, provider 9,000.
 * In free mode the platform takes nothing.
 */
function splitOrderAmount(amount, percentage, freeMode = false) {
  const a = Number(amount);
  const p = Number(percentage);
  if (!Number.isFinite(a) || a < 0) throw new Error('Invalid order amount');
  if (!Number.isFinite(p) || p < 0 || p > 100) throw new Error('Invalid commission percentage');
  const pct = freeMode ? 0 : p;
  const commission = round2((Math.round(a * 100) * pct) / 10000);
  return { orderAmount: round2(a), commissionPct: pct, commission, providerAmount: round2(a - commission) };
}

/** Is provider free mode active right now? settings = { ProviderFreeMode, FreeModeUntil } */
function isFreeModeActive(settings, now = new Date()) {
  if (String(settings.ProviderFreeMode).toLowerCase() !== 'true') return false;
  const until = settings.FreeModeUntil;
  if (!until) return true;
  const d = new Date(until);
  if (Number.isNaN(d.getTime())) return true;
  return now <= d;
}

module.exports = { splitOrderAmount, isFreeModeActive, round2 };
