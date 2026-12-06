'use strict';
const test = require('node:test');
const assert = require('node:assert');
const { splitOrderAmount, isFreeModeActive } = require('../src/services/commission');

test('10% of PKR 10,000', () => {
  assert.deepStrictEqual(splitOrderAmount(10000, 10), {
    orderAmount: 10000, commissionPct: 10, commission: 1000, providerAmount: 9000,
  });
});

test('decimal percentage', () => {
  const r = splitOrderAmount(3333, 7.5);
  assert.strictEqual(r.commission, 249.98);
  assert.strictEqual(r.providerAmount, 3083.02);
});

test('free mode takes no commission', () => {
  const r = splitOrderAmount(10000, 10, true);
  assert.strictEqual(r.commission, 0);
  assert.strictEqual(r.providerAmount, 10000);
});

test('rejects bad input', () => {
  assert.throws(() => splitOrderAmount(-1, 10));
  assert.throws(() => splitOrderAmount(100, 101));
});

test('free mode flag + expiry', () => {
  assert.strictEqual(isFreeModeActive({ ProviderFreeMode: 'false' }), false);
  assert.strictEqual(isFreeModeActive({ ProviderFreeMode: 'true', FreeModeUntil: '' }), true);
  assert.strictEqual(isFreeModeActive({ ProviderFreeMode: 'true', FreeModeUntil: '2020-01-01' }), false);
  assert.strictEqual(isFreeModeActive({ ProviderFreeMode: 'true', FreeModeUntil: '2999-01-01' }), true);
});
