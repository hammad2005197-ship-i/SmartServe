'use strict';
/**
 * Authenticated file access. Every request is checked against who is allowed to see the file:
 *  avatars/, qr/        -> any logged-in user or admin
 *  docs/ (CNIC, selfie) -> admins only
 *  orders/              -> the order's customer / provider, or admin
 *  chat/                -> chat participants, or admin
 *  receipts/            -> the provider who uploaded it, or admin
 *  complaints/          -> the complaint owner, or admin
 */
const express = require('express');
const db = require('../db');
const storage = require('../services/storage');
const { bearer, verifyUserToken, verifyAdminToken } = require('../middleware/auth');
const { ah, ApiError } = require('../utils');

const router = express.Router();

function who(req) {
  const token = bearer(req) || req.query.token; // query token allows Image widgets that cannot send headers
  if (!token) return null;
  try { return { admin: verifyAdminToken(String(token)).sub }; } catch (_) { /* not admin */ }
  try { return { user: verifyUserToken(String(token)).sub }; } catch (_) { return null; }
}

async function allowed(folder, path, id) {
  if (id.admin) return true;
  const uid = id.user;
  const u = await db.one(`SELECT Id FROM Users WHERE Id=@uid AND Status='Active'`, { uid });
  if (!u) return false;
  switch (folder) {
    case 'avatars':
    case 'qr':
      return true;
    case 'orders':
      return !!(await db.one(
        `SELECT TOP 1 1 AS ok FROM OrderImages oi JOIN Orders o ON o.Id=oi.OrderId JOIN Providers p ON p.Id=o.ProviderId
         WHERE oi.BlobPath=@path AND (o.CustomerId=@uid OR p.UserId=@uid)`, { path, uid }));
    case 'chat':
      return !!(await db.one(
        `SELECT TOP 1 1 AS ok FROM Messages m JOIN Chats c ON c.Id=m.ChatId
         WHERE m.ImagePath=@path AND (c.CustomerId=@uid OR c.ProviderUserId=@uid)`, { path, uid }));
    case 'receipts':
      return !!(await db.one(
        `SELECT TOP 1 1 AS ok FROM TopUpRequests t JOIN Providers p ON p.Id=t.ProviderId WHERE t.ReceiptPath=@path AND p.UserId=@uid`, { path, uid }));
    case 'complaints':
      return !!(await db.one('SELECT TOP 1 1 AS ok FROM Complaints WHERE ImagePath=@path AND UserId=@uid', { path, uid }));
    default:
      return false; // docs/ and anything else: admin only
  }
}

router.get('/:folder/:name', ah(async (req, res) => {
  const id = who(req);
  if (!id) throw new ApiError(401, 'Please log in');
  const path = `${req.params.folder}/${req.params.name}`;
  if (!(await allowed(req.params.folder, path, id))) throw new ApiError(403, 'You cannot view this file');
  const f = await storage.read(path);
  if (!f) throw new ApiError(404, 'File not found');
  res.setHeader('Content-Type', f.contentType || 'application/octet-stream');
  res.setHeader('Cache-Control', 'private, max-age=3600');
  f.stream.pipe(res);
}));

module.exports = router;
