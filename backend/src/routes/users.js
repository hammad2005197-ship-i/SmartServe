'use strict';
const express = require('express');
const bcrypt = require('bcryptjs');
const db = require('../db');
const storage = require('../services/storage');
const upload = require('../middleware/upload');
const { requireUser } = require('../middleware/auth');
const { ah, bad, str, normalizePhone, passwordOk, ApiError } = require('../utils');
const { profile } = require('./auth');

const router = express.Router();
router.use(requireUser);

router.put('/me', upload.single('profilePicture'), ah(async (req, res) => {
  const fullName = str(req.body.fullName, { name: 'Full name', min: 3, max: 120, required: false });
  const phone = req.body.phone ? normalizePhone(req.body.phone) : null;
  if (phone && (await db.one('SELECT Id FROM Users WHERE Phone=@p AND Id<>@id', { p: phone, id: req.user.Id }))) {
    throw new ApiError(409, 'This phone number is already used by another account');
  }
  let pic = null;
  if (req.file) {
    pic = await storage.save(req.file, 'avatars');
    if (req.user.ProfilePicture) await storage.remove(req.user.ProfilePicture);
  }
  await db.query(
    `UPDATE Users SET FullName=COALESCE(@fullName, FullName), Phone=COALESCE(@phone, Phone),
       ProfilePicture=COALESCE(@pic, ProfilePicture), UpdatedAt=SYSUTCDATETIME() WHERE Id=@id`,
    { fullName, phone, pic, id: req.user.Id },
  );
  res.json({ user: await profile(req.user.Id) });
}));

router.post('/me/password', ah(async (req, res) => {
  const row = await db.one('SELECT PasswordHash FROM Users WHERE Id=@id', { id: req.user.Id });
  if (row.PasswordHash && !(await bcrypt.compare(String(req.body.currentPassword || ''), row.PasswordHash))) {
    throw bad('Current password is incorrect');
  }
  const pw = passwordOk(req.body.newPassword);
  await db.query('UPDATE Users SET PasswordHash=@h WHERE Id=@id', { h: await bcrypt.hash(pw, 12), id: req.user.Id });
  res.json({ message: 'Password updated' });
}));

/** Lets the app's biometric unlock confirm the password fallback without a full re-login. */
router.post('/me/verify-password', ah(async (req, res) => {
  const row = await db.one('SELECT PasswordHash FROM Users WHERE Id=@id', { id: req.user.Id });
  if (!row.PasswordHash || !(await bcrypt.compare(String(req.body.password || ''), row.PasswordHash))) {
    throw bad('Incorrect password');
  }
  res.json({ ok: true });
}));

module.exports = router;
