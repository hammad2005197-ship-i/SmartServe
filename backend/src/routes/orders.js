'use strict';
const express = require('express');
const db = require('../db');
const storage = require('../services/storage');
const settings = require('../services/settings');
const { notify } = require('../services/notify');
const { splitOrderAmount } = require('../services/commission');
const { ELIGIBLE_SQL } = require('../services/eligibility');
const upload = require('../middleware/upload');
const { requireUser } = require('../middleware/auth');
const { ah, bad, ApiError, str, num, notFound, forbidden } = require('../utils');

const router = express.Router();
router.use(requireUser);

const VISIBLE_LOCATION = ['Accepted', 'InProgress', 'Completed'];

async function myProviderId(userId) {
  const p = await db.one('SELECT Id, Status FROM Providers WHERE UserId=@uid', { uid: userId });
  return p ? p : null;
}

/** Loads an order the current user is part of. role = 'customer' | 'provider'. */
async function loadOrder(orderId, user) {
  const o = await db.one(
    `SELECT o.*, c.Name AS CategoryName, cu.FullName AS CustomerName, cu.ProfilePicture AS CustomerPicture,
        pu.FullName AS ProviderName, pu.ProfilePicture AS ProviderPicture, pu.Id AS ProviderUserId,
        ch.Id AS ChatId, rv.Id AS ReviewId
     FROM Orders o JOIN Categories c ON c.Id=o.CategoryId JOIN Users cu ON cu.Id=o.CustomerId
     JOIN Providers p ON p.Id=o.ProviderId JOIN Users pu ON pu.Id=p.UserId
     LEFT JOIN Chats ch ON ch.OrderId=o.Id LEFT JOIN Reviews rv ON rv.OrderId=o.Id
     WHERE o.Id=@id`, { id: orderId });
  if (!o) throw notFound('Order not found');
  let role = null;
  if (o.CustomerId === user.Id) role = 'customer';
  else if (o.ProviderUserId === user.Id) role = 'provider';
  if (!role) throw forbidden('This order does not belong to you');
  return { o, role };
}

function present(o, role, images = []) {
  const out = { ...o, role, images: images.map((i) => i.BlobPath) };
  // provider sees exact coordinates only for orders they have accepted
  if (role === 'provider' && !VISIBLE_LOCATION.includes(o.Status)) {
    out.Latitude = null;
    out.Longitude = null;
  }
  return out;
}

/* ----------------------------- create ----------------------------- */
router.post('/', upload.array('images', 5), ah(async (req, res) => {
  const providerId = num(req.body.providerId, { name: 'Provider', min: 1 });
  const requirements = str(req.body.requirements, { name: 'Service requirements', min: 10, max: 2000 });
  const address = str(req.body.address, { name: 'Service address', min: 5, max: 300 });
  const bookingDate = str(req.body.bookingDate, { name: 'Booking date' });
  const bookingTime = str(req.body.bookingTime, { name: 'Booking time', max: 10 });
  if (!/^\d{4}-\d{2}-\d{2}$/.test(bookingDate)) throw bad('Booking date must be YYYY-MM-DD');
  const today = new Date(); today.setHours(0, 0, 0, 0);
  if (new Date(bookingDate) < today) throw bad('Booking date cannot be in the past');
  const lat = num(req.body.latitude, { name: 'Latitude', min: -90, max: 90, required: false });
  const lng = num(req.body.longitude, { name: 'Longitude', min: -180, max: 180, required: false });

  const s = await settings.getAll();
  const p = await db.one(
    `SELECT p.Id, p.CategoryId, p.UserId, p.IsAvailable FROM Providers p JOIN Users u ON u.Id=p.UserId JOIN Categories c ON c.Id=p.CategoryId
     WHERE p.Id=@id AND ${ELIGIBLE_SQL}`, { id: providerId, free: s.freeModeActive ? 1 : 0 });
  if (!p) throw bad('This provider is not accepting orders right now', 'PROVIDER_UNAVAILABLE');
  if (p.UserId === req.user.Id) throw bad('You cannot book your own service');
  if (!p.IsAvailable) throw bad('This provider is currently unavailable', 'PROVIDER_UNAVAILABLE');

  const paths = [];
  for (const f of req.files || []) paths.push(await storage.save(f, 'orders'));
  const order = await db.withTransaction(async (tx) => {
    const o = await tx.one(
      `INSERT INTO Orders (CustomerId, ProviderId, CategoryId, Requirements, Address, Latitude, Longitude, BookingDate, BookingTime)
       OUTPUT INSERTED.* VALUES (@cid, @pid, @cat, @req, @addr, @lat, @lng, @date, @time)`,
      { cid: req.user.Id, pid: p.Id, cat: p.CategoryId, req: requirements, addr: address, lat, lng, date: bookingDate, time: bookingTime },
    );
    for (const pth of paths) await tx.query('INSERT INTO OrderImages (OrderId, BlobPath) VALUES (@oid, @p)', { oid: o.Id, p: pth });
    return o;
  });
  await notify(req.user.Id, 'Order submitted', `Your order #${order.Id} was sent to the provider.`, 'ORDER_SUBMITTED', order.Id);
  await notify(p.UserId, 'New service order', `${req.user.FullName} booked you for ${bookingDate} at ${bookingTime}.`, 'NEW_ORDER', order.Id);
  res.status(201).json({ order });
}));

/* ----------------------------- list ----------------------------- */
router.get('/', ah(async (req, res) => {
  const role = req.query.role === 'provider' ? 'provider' : 'customer';
  const params = {};
  let where;
  if (role === 'provider') {
    const p = await myProviderId(req.user.Id);
    if (!p) return res.json({ orders: [] });
    where = 'o.ProviderId=@pid'; params.pid = p.Id;
  } else {
    where = 'o.CustomerId=@uid'; params.uid = req.user.Id;
  }
  if (req.query.status) { where += ' AND o.Status=@status'; params.status = String(req.query.status); }
  const rows = await db.query(
    `SELECT TOP 100 o.Id, o.Status, o.BookingDate, o.BookingTime, o.Amount, o.CreatedAt, o.Address, c.Name AS CategoryName,
        cu.FullName AS CustomerName, pu.FullName AS ProviderName, pu.ProfilePicture AS ProviderPicture, cu.ProfilePicture AS CustomerPicture
     FROM Orders o JOIN Categories c ON c.Id=o.CategoryId JOIN Users cu ON cu.Id=o.CustomerId
     JOIN Providers p ON p.Id=o.ProviderId JOIN Users pu ON pu.Id=p.UserId
     WHERE ${where} ORDER BY o.Id DESC`, params);
  res.json({ orders: rows });
}));

router.get('/:id', ah(async (req, res) => {
  const { o, role } = await loadOrder(Number(req.params.id), req.user);
  const images = await db.query('SELECT BlobPath FROM OrderImages WHERE OrderId=@id', { id: o.Id });
  res.json({ order: present(o, role, images) });
}));

/* ----------------------------- transitions ----------------------------- */
async function transition(orderId, from, to, extraSet = '', extraParams = {}) {
  const row = await db.one(
    `UPDATE Orders SET Status=@to, UpdatedAt=SYSUTCDATETIME() ${extraSet}
     OUTPUT INSERTED.* WHERE Id=@id AND Status IN (${from.map((_, i) => `@f${i}`).join(',')})`,
    { id: orderId, to, ...Object.fromEntries(from.map((f, i) => [`f${i}`, f])), ...extraParams },
  );
  if (!row) throw new ApiError(409, 'The order status has already changed. Please refresh.', 'STATUS_CONFLICT');
  return row;
}

async function providerGuard(o, user) {
  const p = await db.one('SELECT Status FROM Providers WHERE UserId=@uid', { uid: user.Id });
  if (!p || p.Status !== 'Approved') throw forbidden(`Your provider account is ${p ? p.Status : 'not registered'}`, 'PROVIDER_NOT_APPROVED');
}

router.post('/:id/accept', ah(async (req, res) => {
  const { o, role } = await loadOrder(Number(req.params.id), req.user);
  if (role !== 'provider') throw forbidden();
  await providerGuard(o, req.user);
  const amount = num(req.body.amount, { name: 'Quoted amount', min: 0, max: 100000000, required: false });
  const row = await transition(o.Id, ['Pending'], 'Accepted', ', Amount=COALESCE(@amount, Amount)', { amount });
  await db.query(
    `IF NOT EXISTS (SELECT 1 FROM Chats WHERE OrderId=@oid)
       INSERT INTO Chats (OrderId, CustomerId, ProviderUserId) VALUES (@oid, @cid, @puid)`,
    { oid: o.Id, cid: o.CustomerId, puid: req.user.Id });
  await notify(o.CustomerId, 'Order accepted', `${o.ProviderName} accepted order #${o.Id}. You can now chat with the provider.`, 'ORDER_ACCEPTED', o.Id);
  res.json({ order: row });
}));

router.post('/:id/reject', ah(async (req, res) => {
  const { o, role } = await loadOrder(Number(req.params.id), req.user);
  if (role !== 'provider') throw forbidden();
  const reason = str(req.body.reason, { name: 'Reason', max: 300, required: false });
  const row = await transition(o.Id, ['Pending'], 'Rejected', ', RejectReason=@reason', { reason });
  await notify(o.CustomerId, 'Order rejected', `${o.ProviderName} could not take order #${o.Id}${reason ? `: ${reason}` : ''}.`, 'ORDER_REJECTED', o.Id);
  res.json({ order: row });
}));

router.post('/:id/start', ah(async (req, res) => {
  const { o, role } = await loadOrder(Number(req.params.id), req.user);
  if (role !== 'provider') throw forbidden();
  await providerGuard(o, req.user);
  const row = await transition(o.Id, ['Accepted'], 'InProgress');
  await notify(o.CustomerId, 'Service started', `${o.ProviderName} has started work on order #${o.Id}.`, 'ORDER_STARTED', o.Id);
  res.json({ order: row });
}));

router.post('/:id/complete', ah(async (req, res) => {
  const { o, role } = await loadOrder(Number(req.params.id), req.user);
  if (role !== 'provider') throw forbidden();
  const amount = num(req.body.amount ?? o.Amount, { name: 'Final order amount', min: 0, max: 100000000 });
  const s = await settings.getAll();
  const split = splitOrderAmount(amount, s.CommissionPercent, s.freeModeActive);

  const row = await db.withTransaction(async (tx) => {
    const updated = await tx.one(
      `UPDATE Orders SET Status='Completed', Amount=@amount, CompletedAt=SYSUTCDATETIME(), UpdatedAt=SYSUTCDATETIME()
       OUTPUT INSERTED.* WHERE Id=@id AND Status='InProgress'`, { id: o.Id, amount });
    if (!updated) throw new ApiError(409, 'Only an order that is In Progress can be completed', 'STATUS_CONFLICT');
    await tx.query(
      `INSERT INTO Payments (OrderId, ProviderId, OrderAmount, CommissionPct, CommissionAmount, ProviderAmount, FreeMode)
       VALUES (@oid, @pid, @amt, @pct, @com, @pa, @free)`,
      { oid: o.Id, pid: o.ProviderId, amt: split.orderAmount, pct: split.commissionPct, com: split.commission, pa: split.providerAmount, free: s.freeModeActive ? 1 : 0 });
    const w = await tx.one('SELECT Balance FROM Wallets WITH (UPDLOCK) WHERE ProviderId=@pid', { pid: o.ProviderId });
    const after = Number(w.Balance) - split.commission;
    await tx.query(
      `UPDATE Wallets SET Balance=@after, TotalEarnings=TotalEarnings+@pa, TotalCommission=TotalCommission+@com, UpdatedAt=SYSUTCDATETIME()
       WHERE ProviderId=@pid`, { after, pa: split.providerAmount, com: split.commission, pid: o.ProviderId });
    if (split.commission > 0) {
      await tx.query(
        `INSERT INTO WalletTransactions (ProviderId, Type, Amount, BalanceAfter, RefType, RefId, Note)
         VALUES (@pid, 'Commission', @amt, @after, 'Order', @oid, @note)`,
        { pid: o.ProviderId, amt: -split.commission, after, oid: o.Id, note: `${split.commissionPct}% commission on PKR ${split.orderAmount}` });
    }
    return updated;
  });
  await notify(o.CustomerId, 'Order completed', `Order #${o.Id} is complete. Please rate ${o.ProviderName}.`, 'ORDER_COMPLETED', o.Id);
  if (split.commission > 0) {
    await notify(o.ProviderUserId, 'Commission updated', `PKR ${split.commission.toLocaleString()} commission (${split.commissionPct}%) was deducted for order #${o.Id}.`, 'COMMISSION_UPDATED', o.Id);
  }
  res.json({ order: row, split });
}));

router.post('/:id/cancel', ah(async (req, res) => {
  const { o, role } = await loadOrder(Number(req.params.id), req.user);
  const reason = str(req.body.reason, { name: 'Reason', max: 300, required: false });
  const from = role === 'customer' ? ['Pending', 'Accepted'] : ['Accepted'];
  const row = await transition(o.Id, from, 'Cancelled', ', RejectReason=@reason', { reason });
  if (role === 'customer') {
    await notify(o.ProviderUserId, 'Order cancelled', `${o.CustomerName} cancelled order #${o.Id}.`, 'ORDER_CANCELLED', o.Id);
  } else {
    await notify(o.CustomerId, 'Order cancelled', `${o.ProviderName} cancelled order #${o.Id}.`, 'ORDER_CANCELLED', o.Id);
  }
  res.json({ order: row });
}));

module.exports = router;
module.exports.loadOrder = loadOrder;
