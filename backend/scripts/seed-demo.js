'use strict';
/**
 * Creates DEMO accounts so you can try every role immediately.
 *   npm run seed:demo
 * Accounts (change or delete them before any real use!):
 *   Admin     admin@smartserve.demo     / Admin@12345
 *   Customer  customer@smartserve.demo  / Customer123
 *   Provider  provider@smartserve.demo  / Provider123   (approved Electrician)
 * Also adds one DEMO EasyPaisa receiving account (fake numbers) for testing top-ups.
 */
const bcrypt = require('bcryptjs');
const db = require('../src/db');
const storage = require('../src/services/storage');

// 1x1 PNG used as placeholder CNIC/selfie images for the demo provider
const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==', 'base64');

async function user(fullName, email, phone, password) {
  const existing = await db.one('SELECT Id FROM Users WHERE Email=@e', { e: email });
  if (existing) return existing.Id;
  const u = await db.one(
    `INSERT INTO Users (FullName, Email, Phone, PasswordHash, EmailVerified) OUTPUT INSERTED.Id VALUES (@n, @e, @p, @h, 1)`,
    { n: fullName, e: email, p: phone, h: await bcrypt.hash(password, 12) });
  for (const a of ['customer', 'provider']) {
    await db.query(`INSERT INTO TermsAcceptance (UserId, Audience, Version) VALUES (@u, @a, '1.0')`, { u: u.Id, a });
  }
  return u.Id;
}

(async () => {
  try {
    await storage.init();
    // admin
    if (!(await db.one('SELECT Id FROM Admins WHERE Email=@e', { e: 'admin@smartserve.demo' }))) {
      await db.query('INSERT INTO Admins (FullName, Email, PasswordHash) VALUES (@n, @e, @h)',
        { n: 'Demo Admin', e: 'admin@smartserve.demo', h: await bcrypt.hash('Admin@12345', 12) });
    }
    await user('Ali Customer', 'customer@smartserve.demo', '03001112233', 'Customer123');
    const puid = await user('Bilal Electrician', 'provider@smartserve.demo', '03004445566', 'Provider123');

    if (!(await db.one('SELECT Id FROM Providers WHERE UserId=@u', { u: puid }))) {
      const cat = await db.one(`SELECT Id FROM Categories WHERE Name='Electrician'`);
      const p = await db.one(
        `INSERT INTO Providers (UserId, CnicNumber, CategoryId, Experience, ServiceLocation, Latitude, Longitude, Description, Status, ServiceActiveUntil)
         OUTPUT INSERTED.Id VALUES (@u, '35202-1234567-1', @c, '5-10 years', 'Lahore - Gulberg, DHA, Model Town', 31.5204, 74.3587,
         'Certified electrician: house wiring, DB boards, UPS/inverter installation and fault finding.', 'Approved', DATEADD(DAY, 30, SYSUTCDATETIME()))`,
        { u: puid, c: cat.Id });
      for (const t of ['CnicFront', 'CnicBack', 'Selfie']) {
        const pth = await storage.save({ buffer: PNG, mimetype: 'image/png' }, 'docs');
        await db.query('INSERT INTO ProviderDocuments (ProviderId, DocType, BlobPath) VALUES (@p, @t, @b)', { p: p.Id, t, b: pth });
      }
      await db.query(`INSERT INTO ProviderVerification (ProviderId, NewStatus, Reason) VALUES (@p, 'Approved', 'Demo account')`, { p: p.Id });
      await db.query('INSERT INTO Wallets (ProviderId, Balance) VALUES (@p, 1000)', { p: p.Id });
      await db.query(`INSERT INTO WalletTransactions (ProviderId, Type, Amount, BalanceAfter, Note) VALUES (@p, 'Adjustment', 1000, 1000, 'Demo starting balance')`, { p: p.Id });
      await db.query('INSERT INTO Ratings (ProviderId) VALUES (@p)', { p: p.Id });
      await db.query(`INSERT INTO Services (ProviderId, Title, Price, Unit) VALUES (@p, 'Ceiling fan installation', 1500, 'per fan'), (@p, 'Full house wiring', 120, 'per sq ft'), (@p, 'Fault finding visit', 1000, 'per visit')`, { p: p.Id });
    }

    if (!(await db.one(`SELECT Id FROM PaymentAccounts WHERE AccountHolderName LIKE 'DEMO%'`))) {
      await db.query(
        `INSERT INTO PaymentAccounts (Method, AccountHolderName, MobileNumber, Instructions, IsActive, IsDefault)
         VALUES ('EasyPaisa', 'DEMO Smart Serve (not a real account)', '03000000000',
         'DEMO ONLY — replace this account in Admin > Payment Account Management. Send the amount, then upload the receipt and enter the TID.', 1,
         CASE WHEN EXISTS (SELECT 1 FROM PaymentAccounts WHERE IsDefault=1 AND IsDeleted=0) THEN 0 ELSE 1 END)`);
    }
    console.log('✔ Demo data ready:\n  admin@smartserve.demo / Admin@12345\n  customer@smartserve.demo / Customer123\n  provider@smartserve.demo / Provider123');
    process.exit(0);
  } catch (e) {
    console.error('Seed failed:', e.message);
    process.exit(1);
  }
})();
