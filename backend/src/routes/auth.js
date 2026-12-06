'use strict';
const express = require('express');
const crypto = require('crypto');
const bcrypt = require('bcryptjs');
const rateLimit = require('express-rate-limit');
const db = require('../db');
const config = require('../config');
const email = require('../services/email');
const { signUser, signAdmin, requireUser, requireUserAllowUnverified } = require('../middleware/auth');
const { ah, bad, ApiError, str, EMAIL_RE, normalizePhone, passwordOk } = require('../utils');

const router = express.Router();
const limiter = rateLimit({ windowMs: 15 * 60 * 1000, limit: 50, standardHeaders: true, legacyHeaders: false });
router.use(limiter);

const CODE_TTL_MIN = 10;
const RESEND_COOLDOWN_SEC = 60;
const MAX_ATTEMPTS = 5;

const hashCode = (code) => crypto.createHmac('sha256', config.jwtSecret).update(code).digest('hex');

/** Creates + emails a new code. Returns extra response fields (demoCode in demo mode). */
async function issueCode(user, purpose) {
  const last = await db.one(
    `SELECT TOP 1 CreatedAt FROM EmailVerificationCodes WHERE UserId=@uid AND Purpose=@purpose ORDER BY Id DESC`,
    { uid: user.Id, purpose },
  );
  if (last && Date.now() - new Date(last.CreatedAt).getTime() < RESEND_COOLDOWN_SEC * 1000) {
    const wait = Math.ceil(RESEND_COOLDOWN_SEC - (Date.now() - new Date(last.CreatedAt).getTime()) / 1000);
    throw new ApiError(429, `Please wait ${wait} seconds before requesting a new code`, 'COOLDOWN');
  }
  const code = String(crypto.randomInt(100000, 1000000));
  await db.query(`UPDATE EmailVerificationCodes SET UsedAt=SYSUTCDATETIME() WHERE UserId=@uid AND Purpose=@purpose AND UsedAt IS NULL`, { uid: user.Id, purpose });
  await db.query(
    `INSERT INTO EmailVerificationCodes (UserId, Purpose, CodeHash, ExpiresAt)
     VALUES (@uid, @purpose, @hash, DATEADD(MINUTE, ${CODE_TTL_MIN}, SYSUTCDATETIME()))`,
    { uid: user.Id, purpose, hash: hashCode(code) },
  );
  let sent = false;
  let emailError = null;
  try {
    sent = await email.sendCode(user.Email, code, purpose);
  } catch (e) {
    console.error('[email] send failed:', e.message);
    emailError = 'We could not send the email right now. Tap "Resend code" in a minute.';
  }
  const extra = { resendAfter: RESEND_COOLDOWN_SEC, emailSent: sent };
  if (emailError) extra.emailError = emailError;
  if (!sent && config.demoMode) extra.demoCode = code; // only when no real email could be sent
  return extra;
}

async function checkCode(userId, purpose, code) {
  const row = await db.one(
    `SELECT TOP 1 * FROM EmailVerificationCodes WHERE UserId=@uid AND Purpose=@purpose AND UsedAt IS NULL ORDER BY Id DESC`,
    { uid: userId, purpose },
  );
  if (!row) throw bad('No active code. Please request a new one.', 'CODE_INVALID');
  if (new Date(row.ExpiresAt) < new Date()) throw bad('This code has expired. Please request a new one.', 'CODE_EXPIRED');
  if (row.Attempts >= MAX_ATTEMPTS) throw bad('Too many wrong attempts. Please request a new code.', 'CODE_LOCKED');
  const ok = crypto.timingSafeEqual(Buffer.from(hashCode(String(code || '').trim())), Buffer.from(row.CodeHash));
  if (!ok) {
    await db.query('UPDATE EmailVerificationCodes SET Attempts=Attempts+1 WHERE Id=@id', { id: row.Id });
    throw bad(`Incorrect code. ${MAX_ATTEMPTS - row.Attempts - 1} attempts left.`, 'CODE_INVALID');
  }
  await db.query('UPDATE EmailVerificationCodes SET UsedAt=SYSUTCDATETIME() WHERE Id=@id', { id: row.Id });
}

async function currentTermsVersion(audience) {
  const t = await db.one('SELECT TOP 1 Version FROM TermsVersions WHERE Audience=@audience AND IsCurrent=1 ORDER BY Id DESC', { audience });
  return t ? t.Version : '1.0';
}

/** Full profile used by the app after login: user + provider status + terms flags. */
async function profile(userId) {
  const u = await db.one('SELECT Id, FullName, Email, Phone, ProfilePicture, EmailVerified, Status, CreatedAt, CASE WHEN PasswordHash IS NULL THEN 0 ELSE 1 END AS HasPassword FROM Users WHERE Id=@id', { id: userId });
  const p = await db.one(
    `SELECT p.Id, p.Status, p.CategoryId, c.Name AS CategoryName, p.BlockedUntil
     FROM Providers p JOIN Categories c ON c.Id=p.CategoryId WHERE p.UserId=@id`, { id: userId });
  const cv = await currentTermsVersion('customer');
  const pv = await currentTermsVersion('provider');
  const acc = await db.query('SELECT Audience, Version FROM TermsAcceptance WHERE UserId=@id', { id: userId });
  return {
    id: u.Id,
    fullName: u.FullName,
    email: u.Email,
    phone: u.Phone,
    profilePicture: u.ProfilePicture,
    emailVerified: !!u.EmailVerified,
    hasPassword: !!u.HasPassword,
    status: u.Status,
    provider: p ? { id: p.Id, status: p.Status, categoryId: p.CategoryId, categoryName: p.CategoryName, blockedUntil: p.BlockedUntil } : null,
    customerTermsAccepted: acc.some((a) => a.Audience === 'customer' && a.Version === cv),
    providerTermsAccepted: acc.some((a) => a.Audience === 'provider' && a.Version === pv),
    customerTermsVersion: cv,
    providerTermsVersion: pv,
  };
}

/* ---------------- Register (email + password) ---------------- */
router.post('/register', ah(async (req, res) => {
  const fullName = str(req.body.fullName, { name: 'Full name', min: 3, max: 120 });
  const emailAddr = str(req.body.email, { name: 'Email', max: 255 }).toLowerCase();
  if (!EMAIL_RE.test(emailAddr)) throw bad('Enter a valid email address');
  const phone = normalizePhone(req.body.phone);
  const password = passwordOk(req.body.password);
  if (req.body.acceptTerms !== true) throw bad('You must accept the Terms and Conditions');

  if (await db.one('SELECT Id FROM Users WHERE Email=@e', { e: emailAddr })) {
    throw new ApiError(409, 'An account with this email already exists. Please log in.', 'EMAIL_EXISTS');
  }
  if (phone && (await db.one('SELECT Id FROM Users WHERE Phone=@p', { p: phone }))) {
    throw new ApiError(409, 'This phone number is already used by another account', 'PHONE_EXISTS');
  }
  const hash = await bcrypt.hash(password, 12);
  const user = await db.one(
    `INSERT INTO Users (FullName, Email, Phone, PasswordHash) OUTPUT INSERTED.Id, INSERTED.Email
     VALUES (@fullName, @email, @phone, @hash)`,
    { fullName, email: emailAddr, phone, hash },
  );
  const version = await currentTermsVersion('customer');
  await db.query(`INSERT INTO TermsAcceptance (UserId, Audience, Version) VALUES (@uid, 'customer', @v)`, { uid: user.Id, v: version });
  const extra = await issueCode(user, 'verify');
  res.status(201).json({ token: signUser(user.Id), user: await profile(user.Id), ...extra });
}));

/* ---------------- Login ---------------- */
router.post('/login', ah(async (req, res) => {
  const emailAddr = str(req.body.email, { name: 'Email' }).toLowerCase();
  const password = str(req.body.password, { name: 'Password' });
  const user = await db.one('SELECT Id, Email, PasswordHash, Status, EmailVerified FROM Users WHERE Email=@e', { e: emailAddr });
  if (!user || !user.PasswordHash || !(await bcrypt.compare(password, user.PasswordHash))) {
    throw new ApiError(401, user && !user.PasswordHash ? 'This account uses Google Sign-In. Tap "Continue with Google".' : 'Incorrect email or password', 'BAD_CREDENTIALS');
  }
  if (user.Status !== 'Active') throw new ApiError(403, `Your account is ${user.Status.toLowerCase()}. Contact support.`, 'ACCOUNT_' + user.Status.toUpperCase());
  await db.query('UPDATE Users SET LastLoginAt=SYSUTCDATETIME() WHERE Id=@id', { id: user.Id });
  let extra = {};
  if (!user.EmailVerified) {
    try { extra = await issueCode(user, 'verify'); } catch (e) { if (e.code !== 'COOLDOWN') throw e; }
  }
  res.json({ token: signUser(user.Id), user: await profile(user.Id), ...extra });
}));

/* ---------------- Google Sign-In ---------------- */
router.post('/google', ah(async (req, res) => {
  if (!config.googleClientId) throw new ApiError(503, 'Google Sign-In is not configured on the server yet (GOOGLE_CLIENT_ID).', 'GOOGLE_NOT_CONFIGURED');
  const idToken = str(req.body.idToken, { name: 'idToken', max: 5000 });
  const { OAuth2Client } = require('google-auth-library');
  const client = new OAuth2Client(config.googleClientId);
  let payload;
  try {
    const ticket = await client.verifyIdToken({ idToken, audience: config.googleClientId });
    payload = ticket.getPayload();
  } catch (_) {
    throw new ApiError(401, 'Google sign-in failed. Please try again.', 'GOOGLE_INVALID');
  }
  if (!payload.email || !payload.email_verified) throw new ApiError(401, 'Your Google email is not verified', 'GOOGLE_INVALID');
  const emailAddr = payload.email.toLowerCase();

  let user = await db.one('SELECT Id, Status, GoogleId FROM Users WHERE GoogleId=@g OR Email=@e', { g: payload.sub, e: emailAddr });
  if (user) {
    // link Google to an existing email account (same identity -> no duplicate account)
    await db.query(`UPDATE Users SET GoogleId=@g, EmailVerified=1, LastLoginAt=SYSUTCDATETIME() WHERE Id=@id`, { g: payload.sub, id: user.Id });
  } else {
    user = await db.one(
      `INSERT INTO Users (FullName, Email, GoogleId, EmailVerified) OUTPUT INSERTED.Id, INSERTED.Status
       VALUES (@name, @e, @g, 1)`,
      { name: (payload.name || emailAddr.split('@')[0]).slice(0, 120), e: emailAddr, g: payload.sub },
    );
  }
  if (user.Status !== 'Active') throw new ApiError(403, `Your account is ${user.Status.toLowerCase()}.`, 'ACCOUNT_' + user.Status.toUpperCase());
  res.json({ token: signUser(user.Id), user: await profile(user.Id) });
}));

/* ---------------- Email verification ---------------- */
router.post('/send-code', requireUserAllowUnverified, ah(async (req, res) => {
  if (req.user.EmailVerified) return res.json({ alreadyVerified: true });
  res.json(await issueCode(req.user, 'verify'));
}));

router.post('/verify-email', requireUserAllowUnverified, ah(async (req, res) => {
  if (!req.user.EmailVerified) {
    await checkCode(req.user.Id, 'verify', req.body.code);
    await db.query('UPDATE Users SET EmailVerified=1, UpdatedAt=SYSUTCDATETIME() WHERE Id=@id', { id: req.user.Id });
  }
  res.json({ user: await profile(req.user.Id) });
}));

/* ---------------- Forgot / reset password ---------------- */
router.post('/forgot-password', ah(async (req, res) => {
  const emailAddr = str(req.body.email, { name: 'Email' }).toLowerCase();
  const user = await db.one('SELECT Id, Email FROM Users WHERE Email=@e', { e: emailAddr });
  let extra = {};
  if (user) extra = await issueCode(user, 'reset');
  // same answer whether or not the email exists (prevents account enumeration)
  res.json({ message: 'If this email is registered, a reset code has been sent.', ...extra });
}));

router.post('/reset-password', ah(async (req, res) => {
  const emailAddr = str(req.body.email, { name: 'Email' }).toLowerCase();
  const password = passwordOk(req.body.newPassword);
  const user = await db.one('SELECT Id FROM Users WHERE Email=@e', { e: emailAddr });
  if (!user) throw bad('Incorrect code', 'CODE_INVALID');
  await checkCode(user.Id, 'reset', req.body.code);
  await db.query('UPDATE Users SET PasswordHash=@h, EmailVerified=1, UpdatedAt=SYSUTCDATETIME() WHERE Id=@id', { h: await bcrypt.hash(password, 12), id: user.Id });
  res.json({ message: 'Password updated. You can now log in.' });
}));

/* ---------------- Session ---------------- */
router.get('/me', requireUserAllowUnverified, ah(async (req, res) => {
  res.json({ user: await profile(req.user.Id) });
}));

router.post('/accept-terms', requireUser, ah(async (req, res) => {
  const audience = req.body.audience === 'provider' ? 'provider' : 'customer';
  const version = await currentTermsVersion(audience);
  await db.query(
    `IF NOT EXISTS (SELECT 1 FROM TermsAcceptance WHERE UserId=@uid AND Audience=@a AND Version=@v)
       INSERT INTO TermsAcceptance (UserId, Audience, Version) VALUES (@uid, @a, @v)`,
    { uid: req.user.Id, a: audience, v: version },
  );
  res.json({ user: await profile(req.user.Id) });
}));

router.post('/device-token', requireUserAllowUnverified, ah(async (req, res) => {
  const token = str(req.body.token, { name: 'token', max: 500 });
  await db.query(
    `MERGE DeviceTokens AS t USING (SELECT @token AS Token) AS s ON t.Token=s.Token
     WHEN MATCHED THEN UPDATE SET UserId=@uid, UpdatedAt=SYSUTCDATETIME()
     WHEN NOT MATCHED THEN INSERT (UserId, Token) VALUES (@uid, @token);`,
    { token, uid: req.user.Id },
  );
  res.json({ ok: true });
}));

router.post('/logout', requireUserAllowUnverified, ah(async (req, res) => {
  if (req.body.deviceToken) await db.query('DELETE FROM DeviceTokens WHERE Token=@t AND UserId=@uid', { t: req.body.deviceToken, uid: req.user.Id });
  res.json({ ok: true });
}));

/* ---------------- Admin login (separate, own secret) ---------------- */
const adminLimiter = rateLimit({ windowMs: 15 * 60 * 1000, limit: 10, standardHeaders: true, legacyHeaders: false });
router.post('/admin/login', adminLimiter, ah(async (req, res) => {
  const emailAddr = str(req.body.email, { name: 'Email' }).toLowerCase();
  const password = str(req.body.password, { name: 'Password' });
  const admin = await db.one('SELECT * FROM Admins WHERE Email=@e', { e: emailAddr });
  if (!admin || !admin.IsActive || !(await bcrypt.compare(password, admin.PasswordHash))) {
    throw new ApiError(401, 'Incorrect admin email or password', 'BAD_CREDENTIALS');
  }
  await db.query('UPDATE Admins SET LastLoginAt=SYSUTCDATETIME() WHERE Id=@id', { id: admin.Id });
  await db.query(`INSERT INTO AdminAuditLogs (AdminId, Action) VALUES (@id, 'ADMIN_LOGIN')`, { id: admin.Id });
  res.json({ token: signAdmin(admin.Id), admin: { id: admin.Id, fullName: admin.FullName, email: admin.Email } });
}));

module.exports = router;
module.exports.profile = profile;
module.exports.currentTermsVersion = currentTermsVersion;
