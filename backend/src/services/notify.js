'use strict';
const db = require('../db');
const push = require('./push');

let io = null;
function setIo(instance) { io = instance; }

/** Stores an in-app notification, emits it live over the socket, and sends a push. Never throws. */
async function notify(userId, title, body, type, refId = null) {
  try {
    const row = await db.one(
      `INSERT INTO Notifications (UserId, Title, Body, Type, RefId)
       OUTPUT INSERTED.* VALUES (@userId, @title, @body, @type, @refId)`,
      { userId, title, body, type, refId },
    );
    if (io) io.to(`user:${userId}`).emit('notification', row);
    await push.sendToUser(userId, title, body, { type, refId: refId ?? '' });
  } catch (e) {
    console.error('[notify] failed:', e.message);
  }
}

module.exports = { notify, setIo };
