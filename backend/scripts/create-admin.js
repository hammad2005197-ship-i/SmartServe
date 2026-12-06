'use strict';
/**
 * Creates (or resets the password of) an administrator.
 * Usage:  npm run create-admin
 *   or    node scripts/create-admin.js admin@example.com "Admin Name" "StrongPass123"
 */
const readline = require('readline');
const bcrypt = require('bcryptjs');
const db = require('../src/db');

function ask(q, hidden = false) {
  return new Promise((resolve) => {
    const rl = readline.createInterface({ input: process.stdin, output: process.stdout });
    if (hidden) rl._writeToOutput = (s) => rl.output.write(s.includes(q) ? s : '*');
    rl.question(q, (a) => { rl.close(); if (hidden) process.stdout.write('\n'); resolve(a.trim()); });
  });
}

(async () => {
  try {
    const email = (process.argv[2] || await ask('Admin email: ')).toLowerCase();
    const name = process.argv[3] || await ask('Admin full name: ');
    const password = process.argv[4] || await ask('Admin password (min 10 chars): ', true);
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) throw new Error('Invalid email');
    if (!password || password.length < 10) throw new Error('Password must be at least 10 characters');
    const hash = await bcrypt.hash(password, 12);
    const existing = await db.one('SELECT Id FROM Admins WHERE Email=@e', { e: email });
    if (existing) {
      await db.query('UPDATE Admins SET PasswordHash=@h, FullName=@n, IsActive=1 WHERE Id=@id', { h: hash, n: name, id: existing.Id });
      console.log(`✔ Admin ${email} updated`);
    } else {
      await db.query('INSERT INTO Admins (FullName, Email, PasswordHash) VALUES (@n, @e, @h)', { n: name, e: email, h: hash });
      console.log(`✔ Admin ${email} created`);
    }
    process.exit(0);
  } catch (e) {
    console.error('Failed:', e.message);
    process.exit(1);
  }
})();
