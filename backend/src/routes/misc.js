'use strict';
/* Reviews, complaints, notifications, AI assistant, terms, settings for the app. */
const express = require('express');
const db = require('../db');
const ai = require('../services/ai');
const storage = require('../services/storage');
const settings = require('../services/settings');
const upload = require('../middleware/upload');
const { requireUser } = require('../middleware/auth');
const { ah, bad, ApiError, str, num, notFound } = require('../utils');
const rateLimit = require('express-rate-limit');

/* ============================ reviews ============================ */
const reviews = express.Router();
reviews.use(requireUser);
reviews.post('/', ah(async (req, res) => {
  const orderId = num(req.body.orderId, { name: 'Order', min: 1 });
  const stars = num(req.body.stars, { name: 'Rating', min: 1, max: 5 });
  if (!Number.isInteger(stars)) throw bad('Rating must be 1 to 5 stars');
  const comment = str(req.body.comment, { name: 'Review', max: 1000, required: false });
  const o = await db.one('SELECT Id, CustomerId, ProviderId, Status FROM Orders WHERE Id=@id', { id: orderId });
  if (!o || o.CustomerId !== req.user.Id) throw notFound('Order not found');
  if (o.Status !== 'Completed') throw bad('You can review only completed orders');
  try {
    await db.withTransaction(async (tx) => {
      await tx.query('INSERT INTO Reviews (OrderId, CustomerId, ProviderId, Stars, Comment) VALUES (@oid, @cid, @pid, @s, @c)',
        { oid: o.Id, cid: req.user.Id, pid: o.ProviderId, s: stars, c: comment });
      await tx.query(
        `UPDATE Ratings SET AverageRating=(SELECT CAST(AVG(CAST(Stars AS DECIMAL(5,2))) AS DECIMAL(3,2)) FROM Reviews WHERE ProviderId=@pid),
           TotalReviews=(SELECT COUNT(*) FROM Reviews WHERE ProviderId=@pid), UpdatedAt=SYSUTCDATETIME() WHERE ProviderId=@pid`, { pid: o.ProviderId });
    });
  } catch (e) {
    if (/UNIQUE|duplicate/i.test(e.message)) throw new ApiError(409, 'You have already reviewed this order');
    throw e;
  }
  res.status(201).json({ ok: true });
}));

/* ============================ complaints ============================ */
const complaints = express.Router();
complaints.use(requireUser);
complaints.post('/', upload.single('image'), ah(async (req, res) => {
  const subject = str(req.body.subject, { name: 'Subject', min: 3, max: 150 });
  const description = str(req.body.description, { name: 'Description', min: 10, max: 2000 });
  const orderId = num(req.body.orderId, { name: 'Order', min: 1, required: false });
  if (orderId) {
    const o = await db.one(
      `SELECT o.Id FROM Orders o JOIN Providers p ON p.Id=o.ProviderId WHERE o.Id=@id AND (o.CustomerId=@uid OR p.UserId=@uid)`,
      { id: orderId, uid: req.user.Id });
    if (!o) throw bad('You can only complain about your own orders');
  }
  const img = req.file ? await storage.save(req.file, 'complaints') : null;
  const row = await db.one(
    `INSERT INTO Complaints (UserId, OrderId, Subject, Description, ImagePath) OUTPUT INSERTED.*
     VALUES (@uid, @oid, @s, @d, @img)`, { uid: req.user.Id, oid: orderId, s: subject, d: description, img });
  res.status(201).json({ complaint: row });
}));
complaints.get('/mine', ah(async (req, res) => {
  res.json({ complaints: await db.query('SELECT * FROM Complaints WHERE UserId=@uid ORDER BY Id DESC', { uid: req.user.Id }) });
}));

/* ============================ notifications ============================ */
const notifications = express.Router();
notifications.use(requireUser);
notifications.get('/', ah(async (req, res) => {
  const rows = await db.query('SELECT TOP 100 * FROM Notifications WHERE UserId=@uid ORDER BY Id DESC', { uid: req.user.Id });
  const unread = await db.one('SELECT COUNT(*) AS N FROM Notifications WHERE UserId=@uid AND IsRead=0', { uid: req.user.Id });
  res.json({ notifications: rows, unread: unread.N });
}));
notifications.post('/:id/read', ah(async (req, res) => {
  await db.query('UPDATE Notifications SET IsRead=1 WHERE Id=@id AND UserId=@uid', { id: Number(req.params.id), uid: req.user.Id });
  res.json({ ok: true });
}));
notifications.post('/read-all', ah(async (req, res) => {
  await db.query('UPDATE Notifications SET IsRead=1 WHERE UserId=@uid AND IsRead=0', { uid: req.user.Id });
  res.json({ ok: true });
}));

/* ============================ AI assistant ============================ */
const aiRouter = express.Router();
aiRouter.use(requireUser);
aiRouter.use(rateLimit({ windowMs: 60 * 1000, limit: 15, standardHeaders: true, legacyHeaders: false, message: { error: 'Too many questions. Please wait a minute.' } }));
aiRouter.get('/status', (_req, res) => res.json({ demo: !ai.aiConfigured() }));
aiRouter.post('/chat', ah(async (req, res) => {
  res.json(await ai.ask(req.body.messages));
}));

/* ============================ terms (public) ============================ */
const terms = express.Router();
terms.get('/:audience', ah(async (req, res) => {
  const audience = req.params.audience === 'provider' ? 'provider' : 'customer';
  const t = await db.one('SELECT TOP 1 Audience, Version, Content, CreatedAt FROM TermsVersions WHERE Audience=@a AND IsCurrent=1 ORDER BY Id DESC', { a: audience });
  if (!t) throw notFound('Terms not found');
  res.json({ terms: t });
}));

/* ============================ public app settings ============================ */
const appSettings = express.Router();
appSettings.get('/', ah(async (_req, res) => {
  const s = await settings.getAll();
  res.json({
    freeMode: s.freeModeActive,
    freeModeUntil: s.FreeModeUntil || null,
    commissionPercent: s.freeModeActive ? 0 : s.CommissionPercent,
    aiDemo: !ai.aiConfigured(),
  });
}));

module.exports = { reviews, complaints, notifications, aiRouter, terms, appSettings };
