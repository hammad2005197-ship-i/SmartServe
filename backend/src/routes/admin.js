'use strict';
const express = require('express');
const db = require('../db');
const storage = require('../services/storage');
const settings = require('../services/settings');
const upload = require('../middleware/upload');
const { audit } = require('../services/audit');
const { notify } = require('../services/notify');
const { requireAdmin, requireAdminReauth } = require('../middleware/auth');
const { ah, bad, ApiError, str, num, oneOf, notFound } = require('../utils');

const router = express.Router();
router.use(requireAdmin);

/* ============================ dashboard ============================ */
router.get('/stats', ah(async (_req, res) => {
  const s = await settings.getAll();
  const row = await db.one(`SELECT
    (SELECT COUNT(*) FROM Users) AS TotalUsers,
    (SELECT COUNT(*) FROM Users WHERE Status='Active') AS ActiveUsers,
    (SELECT COUNT(*) FROM Users WHERE LastLoginAt > DATEADD(DAY,-30,SYSUTCDATETIME())) AS ActiveLast30Days,
    (SELECT COUNT(*) FROM Providers) AS TotalProviders,
    (SELECT COUNT(*) FROM Providers p JOIN Users u ON u.Id=p.UserId WHERE p.Status='Approved' AND p.IsAvailable=1 AND u.Status='Active') AS ActiveProviders,
    (SELECT COUNT(*) FROM Providers WHERE Status='Pending') AS PendingProviders,
    (SELECT COUNT(*) FROM Providers WHERE Status='Approved') AS ApprovedProviders,
    (SELECT COUNT(*) FROM Providers WHERE Status='Suspended') AS SuspendedProviders,
    (SELECT COUNT(*) FROM Providers WHERE Status IN ('TemporarilyBlocked','PermanentlyBlocked')) AS BlockedProviders,
    (SELECT COUNT(*) FROM Orders) AS TotalOrders,
    (SELECT COUNT(*) FROM Orders WHERE Status='Completed') AS CompletedOrders,
    (SELECT COUNT(*) FROM Orders WHERE Status='Cancelled') AS CancelledOrders,
    (SELECT ISNULL(SUM(OrderAmount),0) FROM Payments) AS GrossOrderValue,
    (SELECT ISNULL(SUM(CommissionAmount),0) FROM Payments) AS TotalCommission,
    (SELECT ISNULL(-SUM(Amount),0) FROM WalletTransactions WHERE Type='ServiceActivation') AS ActivationRevenue,
    (SELECT COUNT(*) FROM TopUpRequests WHERE Status='Pending') AS PendingTopUps,
    (SELECT COUNT(*) FROM Complaints WHERE Status IN ('Submitted','UnderReview','InProgress')) AS OpenComplaints,
    (SELECT COUNT(*) FROM Users WHERE IsReported=1) AS ReportedUsers`);
  row.PlatformRevenue = Number(row.TotalCommission) + Number(row.ActivationRevenue);
  res.json({ stats: row, settings: { freeMode: s.freeModeActive, freeModeUntil: s.FreeModeUntil, commissionPercent: s.CommissionPercent } });
}));

/* ============================ providers ============================ */
const PROVIDER_STATUSES = ['Pending', 'Approved', 'Rejected', 'Suspended', 'TemporarilyBlocked', 'PermanentlyBlocked'];

router.get('/providers', ah(async (req, res) => {
  const params = {};
  let where = '1=1';
  if (req.query.status) { where += ' AND p.Status=@st'; params.st = oneOf(req.query.status, PROVIDER_STATUSES, 'status'); }
  if (req.query.q) { where += ' AND (u.FullName LIKE @q OR u.Email LIKE @q OR p.CnicNumber LIKE @q)'; params.q = `%${String(req.query.q).slice(0, 50)}%`; }
  const rows = await db.query(
    `SELECT TOP 200 p.Id, p.UserId, u.FullName, u.Email, u.Phone, u.ProfilePicture, p.Status, p.Experience, c.Name AS CategoryName,
        p.ServiceLocation, p.CreatedAt, ISNULL(r.AverageRating,0) AS Rating
     FROM Providers p JOIN Users u ON u.Id=p.UserId JOIN Categories c ON c.Id=p.CategoryId LEFT JOIN Ratings r ON r.ProviderId=p.Id
     WHERE ${where} ORDER BY CASE WHEN p.Status='Pending' THEN 0 ELSE 1 END, p.Id DESC`, params);
  res.json({ providers: rows });
}));

router.get('/providers/:id', ah(async (req, res) => {
  const id = Number(req.params.id);
  const p = await db.one(
    `SELECT p.*, u.FullName, u.Email, u.Phone, u.ProfilePicture, u.Status AS UserStatus, u.EmailVerified, c.Name AS CategoryName,
        w.Balance, w.TotalEarnings, w.TotalCommission, ISNULL(r.AverageRating,0) AS Rating, ISNULL(r.TotalReviews,0) AS Reviews
     FROM Providers p JOIN Users u ON u.Id=p.UserId JOIN Categories c ON c.Id=p.CategoryId
     LEFT JOIN Wallets w ON w.ProviderId=p.Id LEFT JOIN Ratings r ON r.ProviderId=p.Id WHERE p.Id=@id`, { id });
  if (!p) throw notFound('Provider not found');
  const docs = await db.query('SELECT DocType, BlobPath, UploadedAt FROM ProviderDocuments WHERE ProviderId=@id', { id });
  const history = await db.query(
    `SELECT v.*, a.FullName AS AdminName FROM ProviderVerification v LEFT JOIN Admins a ON a.Id=v.AdminId WHERE v.ProviderId=@id ORDER BY v.Id DESC`, { id });
  await audit(req.admin.Id, 'VIEW_PROVIDER_DOCUMENTS', 'Provider', id);
  res.json({ provider: p, documents: docs, history });
}));

router.post('/providers/:id/status', ah(async (req, res) => {
  const id = Number(req.params.id);
  const status = oneOf(req.body.status, PROVIDER_STATUSES.filter((s) => s !== 'Pending'), 'status');
  const reason = str(req.body.reason, { name: 'Reason', max: 500, required: ['Rejected', 'Suspended', 'TemporarilyBlocked', 'PermanentlyBlocked'].includes(status) });
  const days = status === 'TemporarilyBlocked' ? num(req.body.blockDays, { name: 'Block days', min: 1, max: 365 }) : null;
  const p = await db.one('SELECT p.Id, p.Status, p.UserId FROM Providers p WHERE p.Id=@id', { id });
  if (!p) throw notFound('Provider not found');
  await db.withTransaction(async (tx) => {
    await tx.query(
      `UPDATE Providers SET Status=@status, BlockedUntil=${days ? 'DATEADD(DAY, @days, SYSUTCDATETIME())' : 'NULL'}, UpdatedAt=SYSUTCDATETIME() WHERE Id=@id`,
      { status, days, id });
    await tx.query('INSERT INTO ProviderVerification (ProviderId, AdminId, OldStatus, NewStatus, Reason) VALUES (@id, @aid, @old, @new, @r)',
      { id, aid: req.admin.Id, old: p.Status, new: status, r: reason });
    // blocked/suspended providers must not keep pending orders
    if (status !== 'Approved') {
      await tx.query(`UPDATE Orders SET Status='Cancelled', RejectReason='Provider unavailable', UpdatedAt=SYSUTCDATETIME() WHERE ProviderId=@id AND Status='Pending'`, { id });
    }
  });
  await audit(req.admin.Id, `PROVIDER_${status.toUpperCase()}`, 'Provider', id, { from: p.Status, reason, days });
  const msg = {
    Approved: ['Account approved 🎉', 'Your provider account is approved. You can now receive orders.', 'ACCOUNT_APPROVED'],
    Rejected: ['Verification rejected', `Your provider application was rejected: ${reason}`, 'ACCOUNT_REJECTED'],
    Suspended: ['Account suspended', `Your provider account was suspended: ${reason}`, 'ACCOUNT_SUSPENDED'],
    TemporarilyBlocked: ['Account temporarily blocked', `Blocked for ${days} days: ${reason}`, 'ACCOUNT_SUSPENDED'],
    PermanentlyBlocked: ['Account permanently blocked', `Reason: ${reason}`, 'ACCOUNT_SUSPENDED'],
  }[status];
  await notify(p.UserId, msg[0], msg[1], msg[2], id);
  res.json({ ok: true });
}));

/** Permanent deletion (requires admin password). Removes identity documents and personal data. */
router.delete('/providers/:id', requireAdminReauth, ah(async (req, res) => {
  const id = Number(req.params.id);
  const p = await db.one('SELECT p.Id, p.UserId, u.Email, u.ProfilePicture FROM Providers p JOIN Users u ON u.Id=p.UserId WHERE p.Id=@id', { id });
  if (!p) throw notFound('Provider not found');
  const docs = await db.query('SELECT BlobPath FROM ProviderDocuments WHERE ProviderId=@id', { id });
  const hasOrders = await db.one('SELECT TOP 1 Id FROM Orders WHERE ProviderId=@id', { id });
  if (hasOrders) {
    // orders/payments must be kept for customers' history and accounting -> anonymise instead of hard delete
    await db.withTransaction(async (tx) => {
      await tx.query('DELETE FROM ProviderDocuments WHERE ProviderId=@id', { id });
      await tx.query('DELETE FROM Services WHERE ProviderId=@id', { id });
      await tx.query(`UPDATE Providers SET Status='PermanentlyBlocked', CnicNumber=CONCAT('DEL-', Id), Description=NULL, Latitude=NULL, Longitude=NULL, IsAvailable=0 WHERE Id=@id`, { id });
      await tx.query(`UPDATE Users SET FullName='Deleted Provider', Email=CONCAT('deleted-', Id, '@deleted.smartserve'), Phone=NULL, PasswordHash=NULL, GoogleId=NULL, ProfilePicture=NULL, Status='Blocked' WHERE Id=@uid`, { uid: p.UserId });
      await tx.query('DELETE FROM DeviceTokens WHERE UserId=@uid', { uid: p.UserId });
    });
  } else {
    await db.withTransaction(async (tx) => {
      await tx.query('DELETE FROM Complaints WHERE UserId=@uid', { uid: p.UserId });
      await tx.query('DELETE FROM TopUpRequests WHERE ProviderId=@id', { id });
      await tx.query('DELETE FROM Providers WHERE Id=@id', { id });
      await tx.query('DELETE FROM Users WHERE Id=@uid AND NOT EXISTS (SELECT 1 FROM Orders WHERE CustomerId=@uid)', { uid: p.UserId });
      await tx.query(`UPDATE Users SET Status='Blocked' WHERE Id=@uid`, { uid: p.UserId });
    });
  }
  for (const d of docs) await storage.remove(d.BlobPath);
  if (p.ProfilePicture) await storage.remove(p.ProfilePicture);
  await audit(req.admin.Id, 'PROVIDER_DELETED', 'Provider', id, { email: p.Email, anonymised: !!hasOrders });
  res.json({ ok: true, anonymised: !!hasOrders });
}));

/* ============================ users ============================ */
router.get('/users', ah(async (req, res) => {
  const params = {};
  let where = '1=1';
  if (req.query.q) { where += ' AND (FullName LIKE @q OR Email LIKE @q OR Phone LIKE @q)'; params.q = `%${String(req.query.q).slice(0, 50)}%`; }
  if (req.query.reported === 'true') where += ' AND IsReported=1';
  if (req.query.status) { where += ' AND Status=@st'; params.st = String(req.query.status); }
  const rows = await db.query(
    `SELECT TOP 200 u.Id, u.FullName, u.Email, u.Phone, u.ProfilePicture, u.Status, u.EmailVerified, u.ViolationCount, u.IsReported,
        u.CreatedAt, u.LastLoginAt, CASE WHEN p.Id IS NULL THEN 0 ELSE 1 END AS IsProvider
     FROM Users u LEFT JOIN Providers p ON p.UserId=u.Id WHERE ${where} ORDER BY u.Id DESC`, params);
  res.json({ users: rows });
}));

router.get('/users/:id', ah(async (req, res) => {
  const id = Number(req.params.id);
  const u = await db.one('SELECT Id, FullName, Email, Phone, ProfilePicture, Status, EmailVerified, ViolationCount, ChatBlockedUntil, IsReported, CreatedAt, LastLoginAt FROM Users WHERE Id=@id', { id });
  if (!u) throw notFound('User not found');
  const orders = await db.query('SELECT TOP 20 Id, Status, BookingDate, Amount, CreatedAt FROM Orders WHERE CustomerId=@id ORDER BY Id DESC', { id });
  const violations = await db.query('SELECT TOP 20 BlockedText, Reasons, CreatedAt FROM ChatModerationLogs WHERE UserId=@id ORDER BY Id DESC', { id });
  const complaintsAgainst = await db.query('SELECT TOP 20 Id, Subject, Status, CreatedAt FROM Complaints WHERE UserId=@id ORDER BY Id DESC', { id });
  res.json({ user: u, orders, violations, complaints: complaintsAgainst });
}));

router.post('/users/:id/status', ah(async (req, res) => {
  const id = Number(req.params.id);
  const status = oneOf(req.body.status, ['Active', 'Suspended', 'Blocked'], 'status');
  const u = await db.one('UPDATE Users SET Status=@status, UpdatedAt=SYSUTCDATETIME() OUTPUT DELETED.Status AS OldStatus WHERE Id=@id', { status, id });
  if (!u) throw notFound('User not found');
  if (status !== 'Active') await db.query('DELETE FROM DeviceTokens WHERE UserId=@id', { id });
  await audit(req.admin.Id, `USER_${status.toUpperCase()}`, 'User', id, { from: u.OldStatus, reason: req.body.reason || null });
  res.json({ ok: true });
}));

router.post('/users/:id/review-report', ah(async (req, res) => {
  const id = Number(req.params.id);
  const lift = req.body.liftChatRestriction === true;
  await db.query(`UPDATE Users SET IsReported=0 ${lift ? ', ChatBlockedUntil=NULL, ViolationCount=0' : ''} WHERE Id=@id`, { id });
  await audit(req.admin.Id, 'USER_REPORT_REVIEWED', 'User', id, { liftChatRestriction: lift });
  res.json({ ok: true });
}));

/* ============================ categories / services ============================ */
router.get('/categories', ah(async (_req, res) => {
  res.json({ categories: await db.query(
    `SELECT c.*, (SELECT COUNT(*) FROM Providers p WHERE p.CategoryId=c.Id) AS ProviderCount FROM Categories c ORDER BY c.SortOrder, c.Name`) });
}));

function categoryBody(b) {
  return {
    name: str(b.name, { name: 'Service name', min: 2, max: 100 }),
    description: str(b.description, { name: 'Description', max: 500, required: false }),
    iconName: str(b.iconName, { name: 'Icon', max: 50, required: false }) || 'build',
    price: num(b.providerTopUpPrice, { name: 'Provider top-up price', min: 0, max: 10000000 }),
    isActive: b.isActive === false ? 0 : 1,
    sortOrder: num(b.sortOrder, { name: 'Sort order', min: 0, max: 10000, required: false }) ?? 100,
  };
}

router.post('/categories', ah(async (req, res) => {
  const c = categoryBody(req.body);
  if (await db.one('SELECT Id FROM Categories WHERE Name=@n', { n: c.name })) throw new ApiError(409, 'A service with this name already exists');
  const row = await db.one(
    `INSERT INTO Categories (Name, Description, IconName, ProviderTopUpPrice, IsActive, SortOrder) OUTPUT INSERTED.*
     VALUES (@name, @description, @iconName, @price, @isActive, @sortOrder)`, c);
  await audit(req.admin.Id, 'CATEGORY_CREATED', 'Category', row.Id, c);
  res.status(201).json({ category: row });
}));

router.put('/categories/:id', ah(async (req, res) => {
  const c = categoryBody(req.body);
  const id = Number(req.params.id);
  if (await db.one('SELECT Id FROM Categories WHERE Name=@n AND Id<>@id', { n: c.name, id })) throw new ApiError(409, 'A service with this name already exists');
  const row = await db.one(
    `UPDATE Categories SET Name=@name, Description=@description, IconName=@iconName, ProviderTopUpPrice=@price,
       IsActive=@isActive, SortOrder=@sortOrder, UpdatedAt=SYSUTCDATETIME() OUTPUT INSERTED.* WHERE Id=@id`, { ...c, id });
  if (!row) throw notFound('Service not found');
  await audit(req.admin.Id, 'CATEGORY_UPDATED', 'Category', id, c);
  res.json({ category: row });
}));

router.delete('/categories/:id', ah(async (req, res) => {
  const id = Number(req.params.id);
  const used = await db.one('SELECT (SELECT COUNT(*) FROM Providers WHERE CategoryId=@id) + (SELECT COUNT(*) FROM Orders WHERE CategoryId=@id) AS N', { id });
  if (used.N > 0) {
    // keep history intact: hide instead of delete
    await db.query('UPDATE Categories SET IsActive=0, UpdatedAt=SYSUTCDATETIME() WHERE Id=@id', { id });
    await audit(req.admin.Id, 'CATEGORY_DEACTIVATED', 'Category', id);
    return res.json({ ok: true, deactivated: true, message: 'This service is used by providers/orders, so it was hidden instead of deleted.' });
  }
  await db.query('DELETE FROM Categories WHERE Id=@id', { id });
  await audit(req.admin.Id, 'CATEGORY_DELETED', 'Category', id);
  res.json({ ok: true, deleted: true });
}));

/* ============================ platform settings ============================ */
router.get('/settings', ah(async (_req, res) => {
  const s = await settings.getAll();
  const history = await db.query(`SELECT TOP 20 cs.Percentage, cs.CreatedAt, a.FullName AS AdminName FROM CommissionSettings cs LEFT JOIN Admins a ON a.Id=cs.ChangedBy ORDER BY cs.Id DESC`);
  res.json({ settings: s, commissionHistory: history });
}));

router.put('/settings/commission', requireAdminReauth, ah(async (req, res) => {
  const pct = num(req.body.percentage, { name: 'Commission percentage', min: 0, max: 100 });
  await db.query('INSERT INTO CommissionSettings (Percentage, ChangedBy) VALUES (@p, @a)', { p: pct, a: req.admin.Id });
  await audit(req.admin.Id, 'COMMISSION_CHANGED', 'Settings', null, { percentage: pct });
  res.json({ ok: true, percentage: pct });
}));

/** FREE MODE: admin can make the app free for providers at any time (no activation fee, no commission). */
router.put('/settings/free-mode', requireAdminReauth, ah(async (req, res) => {
  const enabled = req.body.enabled === true;
  let until = '';
  if (enabled && req.body.until) {
    const d = new Date(req.body.until);
    if (Number.isNaN(d.getTime()) || d < new Date()) throw bad('End date must be a valid future date');
    until = d.toISOString();
  }
  await settings.set('ProviderFreeMode', enabled ? 'true' : 'false', req.admin.Id);
  await settings.set('FreeModeUntil', until, req.admin.Id);
  await audit(req.admin.Id, enabled ? 'FREE_MODE_ON' : 'FREE_MODE_OFF', 'Settings', null, { until: until || null });
  // tell all providers
  const providers = await db.query(`SELECT UserId FROM Providers WHERE Status='Approved'`);
  const text = enabled
    ? `Smart Serve is now FREE for providers${until ? ` until ${new Date(until).toDateString()}` : ''}: no activation fee and no commission.`
    : 'Free mode has ended. Normal service activation fees and commission apply again.';
  for (const p of providers) await notify(p.UserId, enabled ? 'Smart Serve is free for providers 🎉' : 'Free mode ended', text, 'COMMISSION_UPDATED');
  res.json({ ok: true, settings: await settings.getAll() });
}));

router.put('/settings/general', ah(async (req, res) => {
  const days = num(req.body.serviceActivationDays, { name: 'Activation days', min: 1, max: 365, required: false });
  const limit = num(req.body.chatViolationLimit, { name: 'Violation limit', min: 1, max: 50, required: false });
  const hours = num(req.body.chatBlockHours, { name: 'Chat block hours', min: 1, max: 720, required: false });
  if (days) await settings.set('ServiceActivationDays', days, req.admin.Id);
  if (limit) await settings.set('ChatViolationLimit', limit, req.admin.Id);
  if (hours) await settings.set('ChatBlockHours', hours, req.admin.Id);
  await audit(req.admin.Id, 'SETTINGS_UPDATED', 'Settings', null, { days, limit, hours });
  res.json({ ok: true, settings: await settings.getAll() });
}));

/* ============================ payment account management ============================ */
const METHODS = ['EasyPaisa', 'JazzCash', 'SadaPay', 'NayaPay', 'BankTransfer', 'Other'];

router.get('/payment-accounts', ah(async (_req, res) => {
  res.json({ accounts: await db.query('SELECT * FROM PaymentAccounts WHERE IsDeleted=0 ORDER BY IsDefault DESC, Id DESC') });
}));

router.get('/payment-accounts/history', ah(async (_req, res) => {
  res.json({ history: await db.query(
    `SELECT TOP 200 h.*, a.FullName AS AdminName FROM PaymentAccountChangeHistory h JOIN Admins a ON a.Id=h.AdminId ORDER BY h.Id DESC`) });
}));

function accountBody(b) {
  const method = oneOf(b.method, METHODS, 'Payment method');
  const acc = {
    method,
    holder: str(b.accountHolderName, { name: 'Account holder name', min: 3, max: 120 }),
    number: str(b.accountNumber, { name: 'Account number', max: 50, required: false }),
    mobile: str(b.mobileNumber, { name: 'Mobile number', max: 20, required: false }),
    bank: str(b.bankName, { name: 'Bank name', max: 100, required: false }),
    iban: str(b.iban, { name: 'IBAN', max: 34, required: false }),
    branch: str(b.branchInfo, { name: 'Branch information', max: 200, required: false }),
    instructions: str(b.instructions, { name: 'Payment instructions', max: 1000, required: false }),
    isActive: b.isActive === 'false' || b.isActive === false ? 0 : 1,
  };
  if (['EasyPaisa', 'JazzCash', 'SadaPay', 'NayaPay'].includes(method) && !acc.mobile && !acc.number) throw bad('Mobile number or account number is required');
  if (method === 'BankTransfer' && (!acc.bank || (!acc.iban && !acc.number))) throw bad('Bank name and IBAN/account number are required');
  if (acc.iban && !/^PK\d{2}[A-Z]{4}\d{16}$/i.test(acc.iban.replace(/\s/g, ''))) throw bad('IBAN must look like PK36SCBL0000001123456702');
  if (acc.iban) acc.iban = acc.iban.replace(/\s/g, '').toUpperCase();
  return acc;
}

async function history(accountId, adminId, action, oldData, newData) {
  await db.query(
    'INSERT INTO PaymentAccountChangeHistory (AccountId, AdminId, Action, OldData, NewData) VALUES (@id, @a, @act, @o, @n)',
    { id: accountId, a: adminId, act: action, o: oldData ? JSON.stringify(oldData) : null, n: newData ? JSON.stringify(newData) : null });
  await audit(adminId, `PAYMENT_ACCOUNT_${action}`, 'PaymentAccount', accountId);
}

router.post('/payment-accounts', upload.single('qrCode'), requireAdminReauth, ah(async (req, res) => {
  const a = accountBody(req.body);
  const qr = req.file ? await storage.save(req.file, 'qr') : null;
  const row = await db.one(
    `INSERT INTO PaymentAccounts (Method, AccountHolderName, AccountNumber, MobileNumber, BankName, IBAN, BranchInfo, QrCodePath, Instructions, IsActive)
     OUTPUT INSERTED.* VALUES (@method, @holder, @number, @mobile, @bank, @iban, @branch, @qr, @instructions, @isActive)`, { ...a, qr });
  const anyDefault = await db.one('SELECT Id FROM PaymentAccounts WHERE IsDefault=1 AND IsDeleted=0');
  if (!anyDefault && row.IsActive) await db.query('UPDATE PaymentAccounts SET IsDefault=1 WHERE Id=@id', { id: row.Id });
  await history(row.Id, req.admin.Id, 'CREATED', null, row);
  res.status(201).json({ account: row });
}));

router.put('/payment-accounts/:id', upload.single('qrCode'), requireAdminReauth, ah(async (req, res) => {
  const id = Number(req.params.id);
  const old = await db.one('SELECT * FROM PaymentAccounts WHERE Id=@id AND IsDeleted=0', { id });
  if (!old) throw notFound('Account not found');
  const a = accountBody(req.body);
  const qr = req.file ? await storage.save(req.file, 'qr') : (req.body.removeQr === 'true' ? null : old.QrCodePath);
  const row = await db.one(
    `UPDATE PaymentAccounts SET Method=@method, AccountHolderName=@holder, AccountNumber=@number, MobileNumber=@mobile, BankName=@bank,
       IBAN=@iban, BranchInfo=@branch, QrCodePath=@qr, Instructions=@instructions, IsActive=@isActive,
       IsDefault=CASE WHEN @isActive=0 THEN 0 ELSE IsDefault END, UpdatedAt=SYSUTCDATETIME()
     OUTPUT INSERTED.* WHERE Id=@id`, { ...a, qr, id });
  if (old.QrCodePath && old.QrCodePath !== qr) await storage.remove(old.QrCodePath);
  await history(id, req.admin.Id, 'UPDATED', old, row);
  res.json({ account: row });
}));

router.post('/payment-accounts/:id/active', requireAdminReauth, ah(async (req, res) => {
  const id = Number(req.params.id);
  const active = req.body.active === true ? 1 : 0;
  const row = await db.one(
    `UPDATE PaymentAccounts SET IsActive=@active, IsDefault=CASE WHEN @active=0 THEN 0 ELSE IsDefault END, UpdatedAt=SYSUTCDATETIME()
     OUTPUT INSERTED.* WHERE Id=@id AND IsDeleted=0`, { active, id });
  if (!row) throw notFound('Account not found');
  await history(id, req.admin.Id, active ? 'ACTIVATED' : 'DEACTIVATED', null, { IsActive: active });
  res.json({ account: row });
}));

router.post('/payment-accounts/:id/default', requireAdminReauth, ah(async (req, res) => {
  const id = Number(req.params.id);
  await db.withTransaction(async (tx) => {
    const a = await tx.one('SELECT Id, IsActive FROM PaymentAccounts WHERE Id=@id AND IsDeleted=0', { id });
    if (!a) throw notFound('Account not found');
    if (!a.IsActive) throw bad('Activate the account before making it default');
    await tx.query('UPDATE PaymentAccounts SET IsDefault=0 WHERE IsDefault=1', {});
    await tx.query('UPDATE PaymentAccounts SET IsDefault=1, UpdatedAt=SYSUTCDATETIME() WHERE Id=@id', { id });
  });
  await history(id, req.admin.Id, 'SET_DEFAULT', null, { IsDefault: true });
  res.json({ ok: true });
}));

router.delete('/payment-accounts/:id', requireAdminReauth, ah(async (req, res) => {
  const id = Number(req.params.id);
  const old = await db.one('SELECT * FROM PaymentAccounts WHERE Id=@id AND IsDeleted=0', { id });
  if (!old) throw notFound('Account not found');
  // soft delete: top-up requests keep pointing to the account for audit purposes
  await db.query('UPDATE PaymentAccounts SET IsDeleted=1, IsActive=0, IsDefault=0, UpdatedAt=SYSUTCDATETIME() WHERE Id=@id', { id });
  await history(id, req.admin.Id, 'DELETED', old, null);
  res.json({ ok: true });
}));

/* ============================ top-up requests ============================ */
router.get('/topups', ah(async (req, res) => {
  const st = req.query.status ? oneOf(req.query.status, ['Pending', 'Approved', 'Rejected'], 'status') : 'Pending';
  const rows = await db.query(
    `SELECT TOP 200 t.*, u.FullName AS ProviderName, u.Email AS ProviderEmail, a.AccountHolderName, a.AccountNumber, a.MobileNumber, a.IBAN,
        ad.FullName AS ReviewedByName
     FROM TopUpRequests t JOIN Providers p ON p.Id=t.ProviderId JOIN Users u ON u.Id=p.UserId
     JOIN PaymentAccounts a ON a.Id=t.AccountId LEFT JOIN Admins ad ON ad.Id=t.ReviewedBy
     WHERE t.Status=@st ORDER BY t.Id ${st === 'Pending' ? 'ASC' : 'DESC'}`, { st });
  res.json({ topups: rows });
}));

router.post('/topups/:id/approve', requireAdminReauth, ah(async (req, res) => {
  const id = Number(req.params.id);
  const result = await db.withTransaction(async (tx) => {
    // the WHERE Status='Pending' + UPDLOCK guarantees a request can be approved only once
    const t = await tx.one(`SELECT * FROM TopUpRequests WITH (UPDLOCK, ROWLOCK) WHERE Id=@id`, { id });
    if (!t) throw notFound('Request not found');
    if (t.Status !== 'Pending') throw new ApiError(409, `This request was already ${t.Status.toLowerCase()}`, 'ALREADY_REVIEWED');
    await tx.query(`UPDATE TopUpRequests SET Status='Approved', ReviewedBy=@a, ReviewedAt=SYSUTCDATETIME() WHERE Id=@id AND Status='Pending'`, { a: req.admin.Id, id });
    const w = await tx.one('SELECT Balance FROM Wallets WITH (UPDLOCK) WHERE ProviderId=@pid', { pid: t.ProviderId });
    const after = Number(w.Balance) + Number(t.Amount);
    await tx.query('UPDATE Wallets SET Balance=@after, UpdatedAt=SYSUTCDATETIME() WHERE ProviderId=@pid', { after, pid: t.ProviderId });
    await tx.query(
      `INSERT INTO WalletTransactions (ProviderId, Type, Amount, BalanceAfter, RefType, RefId, Note)
       VALUES (@pid, 'TopUp', @amt, @after, 'TopUpRequest', @id, @note)`,
      { pid: t.ProviderId, amt: t.Amount, after, id, note: `${t.Method} • Txn ${t.TransactionId}` });
    const p = await tx.one('SELECT UserId FROM Providers WHERE Id=@pid', { pid: t.ProviderId });
    return { t, after, userId: p.UserId };
  });
  await audit(req.admin.Id, 'TOPUP_APPROVED', 'TopUpRequest', id, { amount: result.t.Amount, provider: result.t.ProviderId });
  await notify(result.userId, 'Wallet updated', `PKR ${Number(result.t.Amount).toLocaleString()} top-up approved. New balance: PKR ${result.after.toLocaleString()}.`, 'WALLET_UPDATED', id);
  res.json({ ok: true, balance: result.after });
}));

router.post('/topups/:id/reject', requireAdminReauth, ah(async (req, res) => {
  const id = Number(req.params.id);
  const reason = str(req.body.reason, { name: 'Rejection reason', min: 5, max: 300 });
  const t = await db.one(
    `UPDATE TopUpRequests SET Status='Rejected', RejectReason=@r, ReviewedBy=@a, ReviewedAt=SYSUTCDATETIME()
     OUTPUT INSERTED.* WHERE Id=@id AND Status='Pending'`, { r: reason, a: req.admin.Id, id });
  if (!t) throw new ApiError(409, 'This request was already reviewed', 'ALREADY_REVIEWED');
  const p = await db.one('SELECT UserId FROM Providers WHERE Id=@pid', { pid: t.ProviderId });
  await audit(req.admin.Id, 'TOPUP_REJECTED', 'TopUpRequest', id, { reason });
  await notify(p.UserId, 'Top-up rejected', `Your PKR ${Number(t.Amount).toLocaleString()} top-up was rejected: ${reason}`, 'WALLET_UPDATED', id);
  res.json({ ok: true });
}));

/* ============================ complaints ============================ */
router.get('/complaints', ah(async (req, res) => {
  const params = {};
  let where = '1=1';
  if (req.query.status) { where = 'c.Status=@st'; params.st = String(req.query.status); }
  res.json({ complaints: await db.query(
    `SELECT TOP 200 c.*, u.FullName AS UserName, u.Email AS UserEmail FROM Complaints c JOIN Users u ON u.Id=c.UserId
     WHERE ${where} ORDER BY c.Id DESC`, params) });
}));

router.put('/complaints/:id', ah(async (req, res) => {
  const id = Number(req.params.id);
  const status = oneOf(req.body.status, ['Submitted', 'UnderReview', 'InProgress', 'Resolved', 'Rejected'], 'status');
  const note = str(req.body.adminNote, { name: 'Note', max: 1000, required: false });
  const c = await db.one(
    `UPDATE Complaints SET Status=@status, AdminNote=COALESCE(@note, AdminNote), UpdatedAt=SYSUTCDATETIME() OUTPUT INSERTED.* WHERE Id=@id`,
    { status, note, id });
  if (!c) throw notFound('Complaint not found');
  await audit(req.admin.Id, 'COMPLAINT_UPDATED', 'Complaint', id, { status, note });
  await notify(c.UserId, 'Complaint updated', `Complaint #${id} is now ${status.replace(/([a-z])([A-Z])/g, '$1 $2')}.${note ? ` ${note}` : ''}`, 'COMPLAINT_UPDATED', id);
  res.json({ complaint: c });
}));

/* ============================ orders, logs, terms ============================ */
router.get('/orders', ah(async (req, res) => {
  const params = {};
  let where = '1=1';
  if (req.query.status) { where = 'o.Status=@st'; params.st = String(req.query.status); }
  res.json({ orders: await db.query(
    `SELECT TOP 200 o.Id, o.Status, o.BookingDate, o.Amount, o.CreatedAt, c.Name AS CategoryName, cu.FullName AS CustomerName, pu.FullName AS ProviderName
     FROM Orders o JOIN Categories c ON c.Id=o.CategoryId JOIN Users cu ON cu.Id=o.CustomerId JOIN Providers p ON p.Id=o.ProviderId JOIN Users pu ON pu.Id=p.UserId
     WHERE ${where} ORDER BY o.Id DESC`, params) });
}));

router.get('/audit-logs', ah(async (_req, res) => {
  res.json({ logs: await db.query(
    `SELECT TOP 300 l.*, a.FullName AS AdminName FROM AdminAuditLogs l LEFT JOIN Admins a ON a.Id=l.AdminId ORDER BY l.Id DESC`) });
}));

router.get('/moderation-logs', ah(async (_req, res) => {
  res.json({ logs: await db.query(
    `SELECT TOP 300 m.*, u.FullName, u.Email, u.ViolationCount FROM ChatModerationLogs m JOIN Users u ON u.Id=m.UserId ORDER BY m.Id DESC`) });
}));

router.post('/terms', ah(async (req, res) => {
  const audience = oneOf(req.body.audience, ['customer', 'provider'], 'audience');
  const version = str(req.body.version, { name: 'Version', min: 1, max: 20 });
  const content = str(req.body.content, { name: 'Content', min: 50, max: 100000 });
  if (await db.one('SELECT Id FROM TermsVersions WHERE Audience=@a AND Version=@v', { a: audience, v: version })) {
    throw new ApiError(409, 'This version already exists. Use a new version number.');
  }
  await db.withTransaction(async (tx) => {
    await tx.query('UPDATE TermsVersions SET IsCurrent=0 WHERE Audience=@a', { a: audience });
    await tx.query('INSERT INTO TermsVersions (Audience, Version, Content) VALUES (@a, @v, @c)', { a: audience, v: version, c: content });
  });
  await audit(req.admin.Id, 'TERMS_UPDATED', 'Terms', null, { audience, version });
  res.status(201).json({ ok: true });
}));

module.exports = router;
