'use strict';
const { Server } = require('socket.io');
const db = require('./db');
const { verifyUserToken } = require('./middleware/auth');
const { chatFor } = require('./routes/chat');

/**
 * Real-time layer. Messages are SENT through the REST API (so server-side moderation always runs);
 * the socket only delivers them live, plus typing indicators and delivery receipts.
 */
function attachSocket(httpServer, corsOrigin) {
  const io = new Server(httpServer, { cors: { origin: corsOrigin }, path: '/socket.io' });

  io.use(async (socket, next) => {
    try {
      const token = socket.handshake.auth?.token || socket.handshake.query?.token;
      const p = verifyUserToken(String(token));
      const u = await db.one('SELECT Id, Status FROM Users WHERE Id=@id', { id: p.sub });
      if (!u || u.Status !== 'Active') return next(new Error('unauthorized'));
      socket.userId = u.Id;
      next();
    } catch (_) {
      next(new Error('unauthorized'));
    }
  });

  io.on('connection', (socket) => {
    socket.join(`user:${socket.userId}`);

    socket.on('join_chat', async ({ orderId } = {}, ack) => {
      try {
        const c = await chatFor(Number(orderId), socket.userId);
        socket.join(`chat:${c.Id}`);
        ack?.({ ok: true, chatId: c.Id });
      } catch (e) {
        ack?.({ ok: false, error: e.message });
      }
    });

    socket.on('leave_chat', ({ chatId } = {}) => socket.leave(`chat:${chatId}`));

    socket.on('typing', ({ chatId } = {}) => {
      if (socket.rooms.has(`chat:${chatId}`)) socket.to(`chat:${chatId}`).emit('typing', { chatId, userId: socket.userId });
    });

    socket.on('delivered', async ({ chatId, messageId } = {}) => {
      if (!socket.rooms.has(`chat:${chatId}`)) return;
      const rows = await db.query(
        `UPDATE Messages SET Status='Delivered', DeliveredAt=SYSUTCDATETIME() OUTPUT INSERTED.Id
         WHERE Id=@mid AND ChatId=@cid AND SenderId<>@uid AND Status='Sent'`,
        { mid: Number(messageId), cid: Number(chatId), uid: socket.userId }).catch(() => []);
      if (rows.length) io.to(`chat:${chatId}`).emit('status', { ids: [Number(messageId)], status: 'Delivered' });
    });
  });

  return io;
}

module.exports = { attachSocket };
