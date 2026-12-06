'use strict';
const test = require('node:test');
const assert = require('node:assert');
const { moderateMessage } = require('../src/services/moderation');

const mustBlock = [
  '03001234567',
  'call me 0300 1234567',
  'my number is 0300-123-4567',
  '+92 300 1234567',
  '92-300-1234567',
  '0 3 0 0 1 2 3 4 5 6 7',
  'O3OO1234567',
  'zero three zero zero one two three four five six seven',
  'example@gmail.com',
  'example at gmail dot com',
  'example(at)gmail(dot)com',
  'wa.me/923001234567',
  'wa.me/example',
  'instagram.com/example',
  'facebook.com/someone',
  'https://tiktok.com/@abc',
  'add me on snapchat',
  'my insta is @john.builder',
  'whatsapp me please',
  'whats app pe baat karo',
  'follow me @ali_painter',
  'visit www.mysite.pk',
  'check mysite . com',
  'ig: ali.builder add me',
  't.me/ali123',
];

const mustAllow = [
  'I will come tomorrow at 10:30 am',
  'The total cost will be 5000 rupees',
  'Room size is 10x12 and needs about 25 bags of cement',
  'Prices: 5000 5500 6000 depending on paint brand',
  'Order #1234 is ready',
  'Please send the pictures of the bathroom here in chat',
  'Kitchen cabinet will cost PKR 45,000 including material',
  'I need 3 electricians for 2 days',
  'ok sir, main kal 9 baje aa jaunga',
  'Do you want ceramic or porcelain tiles?',
  'The wall is 12 ft by 9 ft',
  'Payment 15000 after completion',
  'at 5 pm we will start the work',
];

for (const msg of mustBlock) {
  test(`blocks: ${msg}`, () => {
    const r = moderateMessage(msg);
    assert.strictEqual(r.blocked, true, `expected block, got ${JSON.stringify(r)}`);
  });
}

for (const msg of mustAllow) {
  test(`allows: ${msg}`, () => {
    const r = moderateMessage(msg);
    assert.strictEqual(r.blocked, false, `expected allow, got ${JSON.stringify(r)}`);
  });
}
