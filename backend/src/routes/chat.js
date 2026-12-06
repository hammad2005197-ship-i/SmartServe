'use strict';
const express = require('express');
const db = require('../db');
const storage = require('../services/storage');
const settings = require('../services/settings');
const { notify } = require('../services/notify');
const { moderateMessage } = require('../services/moderation');
const upload = require('../middleware/upload');
const { requireUser } = require('../middleware/auth');
const { ah, ApiError, forbidden, notFound } = require('../utils');

const router = express.Router();
router.use(requireUser);

let io = null;
router.setIo = (i) => { io = i; };

const CHAT_OPEN = ['Accepted', 'InProgress', 'Completed'];

/** Returns the chat for an order if the user is a participant and the order was accepted. */
async function chatFor(orderId, userId) {
  const c = await db.one(
    `SELECT ch.*, o.Status AS OrderStatus FROM Chats ch JOIN Orders o ON o.Id=ch.OrderId WHERE ch.OrderId=@oid`, { oid: orderId });
  if (!c) throw notFound('Chat becomes available after the provider accepts the order');
  if (c.CustomerId !== userId && c.ProviderUserId !== userId) throw forbidden('This chat does not belong to you');
  c.otherUserId = c.CustomerId === userId ? c.ProviderUserId : c.CustomerId;
  return c;
}

router.get('/', ah(async (req, res) => {
  const rows = await db.query(
    `SELECT ch.Id, ch.OrderId, o.Status AS OrderStatus, cat.Name AS CategoryName,
        CASE WHEN ch.CustomerId=@uid THEN pu.FullName ELSE cu.FullName END AS OtherName,
        CASE WHEN ch.CustomerId=@uid THEN pu.ProfilePicture ELSE cu.ProfilePicture END AS OtherPicture,
        (SELECT TOP 1 ISNULL(Body, '📷 Photo') FROM Messages m WHERE m.ChatId=ch.Id ORDER BY m.Id DESC) AS LastMessage,
        (SELECT TOP 1 CreatedAt FROM Messages m WHERE m.ChatId=ch.Id ORDER BY m.Id DESC) AS LastAt,
        (SELECT COUNT(*) FROM Messages m WHERE m.ChatId=ch.Id AND m.SenderId<>@uid AND m.ReadAt IS NULL) AS Unread
     FROM Chats ch JOIN Orders o ON o.Id=ch.OrderId JOIN Categories cat ON cat.Id=o.CategoryId
     JOIN Users cu ON cu.Id=ch.CustomerId JOIN Users pu ON pu.Id=ch.ProviderUserId
     WHERE ch.CustomerId=@uid OR ch.ProviderUserId=@uid
     ORDER BY ISNULL((SELECT MAX(Id) FROM Messages m WHERE m.ChatId=ch.Id), 0) DESC, ch.Id DESC`, { uid: req.user.Id });
  res.json({ chats: rows });
}));

router.get('/:orderId/messages', ah(async (req, res) => {
  const c = await chatFor(Number(req.params.orderId), req.user.Id);
  const after = Number(req.query.after) || 0;
  const rows = await db.query(
    `SELECT TOP 200 Id, ChatId, SenderId, Body, ImagePath, Status, DeliveredAt, ReadAt, CreatedAt
     FROM Messages WHERE ChatId=@cid AND Id>@after ORDER BY Id`, { cid: c.Id, after });
  // whatever the recipient fetched is now delivered
  const upd = await db.query(
    `UPDATE Messages SET Status='Delivered', DeliveredAt=SYSUTCDATETIME() OUTPUT INSERTED.Id
     WHERE ChatId=@cid AND SenderId<>@uid AND Status='Sent'`, { cid: c.Id, uid: req.user.Id });
  if (upd.length && io) io.to(`chat:${c.Id}`).emit('status', { ids: upd.map((r) => Number(r.Id)), status: 'Delivered' });
  res.json({ chatId: c.Id, orderStatus: c.OrderStatus, canSend: CHAT_OPEN.includes(c.OrderStatus), messages: rows });
}));

router.post('/:orderId/messages', upload.single('image'), ah(async (req, res) => {
  const c = await chatFor(Number(req.params.orderId), req.user.Id);
  if (!CHAT_OPEN.includes(c.OrderStatus)) throw new ApiError(403, 'Chat is closed for this order', 'CHAT_CLOSED');
  if (req.user.ChatBlockedUntil && new Date(req.user.ChatBlockedUntil) > new Date()) {
    throw new ApiError(403, `Your chat is restricted until ${new Date(req.user.ChatBlockedUntil).toLocaleString()} because of repeated contact-sharing attempts.`, 'CHAT_RESTRICTED');
  }
  const body = req.body.body ? String(req.body.body).trim().slice(0, 2000) : null;
  if (!body && !req.file) throw new ApiError(400, 'Message is empty');

  if (body) {
    const mod = moderateMessage(body);
    if (mod.blocked) {
      const s = await settings.getAll();
      const limit = Number(s.ChatViolationLimit || 3);
      const hours = Number(s.ChatBlockHours || 24);
      await db.query('INSERT INTO ChatModerationLogs (ChatId, UserId, BlockedText, Reasons) VALUES (@cid, @uid, @t, @r)',
        { cid: c.Id, uid: req.user.Id, t: body, r: mod.reasons.join(',') });
      const u = await db.one(
        `UPDATE Users SET ViolationCount=ViolationCount+1 OUTPUT INSERTED.ViolationCount WHERE Id=@id`, { id: req.user.Id });
      let extra = '';
      if (u.ViolationCount >= limit) {
        await db.query(
          `UPDATE Users SET IsReported=1, ChatBlockedUntil=DATEADD(HOUR, @h, SYSUTCDATETIME()) WHERE Id=@id`, { h: hours, id: req.user.Id });
        await db.query(
          `INSERT INTO AdminAuditLogs (Action, TargetType, TargetId, Details) VALUES ('AUTO_CHAT_RESTRICTION', 'User', @id, @d)`,
          { id: req.user.Id, d: JSON.stringify({ violations: u.ViolationCount, hours }) });
        extra = ` Your chat has been restricted for ${hours} hours and the admin has been notified.`;
      }
      throw new ApiError(422,
        `For your safety, sharing phone numbers, emails, WhatsApp or social media details is not allowed on Smart Serve. This message was not sent.${extra}`,
        'CONTACT_BLOCKED');
    }
  }
  const imagePath = req.file ? await storage.save(req.file, 'chat') : null;
  const msg = await db.one(
    `INSERT INTO Messages (ChatId, SenderId, Body, ImagePath) OUTPUT INSERTED.* VALUES (@cid, @uid, @body, @img)`,
    { cid: c.Id, uid: req.user.Id, body, img: imagePath });
  if (io) io.to(`chat:${c.Id}`).emit('message', msg);
  await notify(c.otherUserId, `New message from ${req.user.FullName}`, body ? body.slice(0, 100) : '📷 Photo', 'NEW_MESSAGE', c.OrderId);
  res.status(201).json({ message: msg });
}));

router.post('/:orderId/read', ah(async (req, res) => {
  const c = await chatFor(Number(req.params.orderId), req.user.Id);
  const upd = await db.query(
    `UPDATE Messages SET Status='Read', ReadAt=SYSUTCDATETIME(), DeliveredAt=ISNULL(DeliveredAt, SYSUTCDATETIME()) OUTPUT INSERTED.Id
     WHERE ChatId=@cid AND SenderId<>@uid AND ReadAt IS NULL`, { cid: c.Id, uid: req.user.Id });
  if (upd.length && io) io.to(`chat:${c.Id}`).emit('status', { ids: upd.map((r) => Number(r.Id)), status: 'Read' });
  res.json({ updated: upd.length });
}));

module.exports = router;
module.exports.chatFor = chatFor;
