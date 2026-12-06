'use strict';
const jwt = require('jsonwebtoken');
const bcrypt = require('bcryptjs');
const config = require('../config');
const db = require('../db');
const { ApiError, forbidden } = require('../utils');

function signUser(userId) {
  return jwt.sign({ sub: userId, typ: 'user' }, config.jwtSecret, { expiresIn: '30d', audience: 'smartserve-app' });
}
function signAdmin(adminId) {
  return jwt.sign({ sub: adminId, typ: 'admin' }, config.adminJwtSecret, { expiresIn: '8h', audience: 'smartserve-admin' });
}

function bearer(req) {
  const h = req.headers.authorization || '';
  return h.startsWith('Bearer ') ? h.slice(7) : null;
}

function verifyUserToken(token) {
  const p = jwt.verify(token, config.jwtSecret, { audience: 'smartserve-app' });
  if (p.typ !== 'user') throw new Error('wrong token type');
  return p;
}
function verifyAdminToken(token) {
  const p = jwt.verify(token, config.adminJwtSecret, { audience: 'smartserve-admin' });
  if (p.typ !== 'admin') throw new Error('wrong token type');
  return p;
}

/** Authenticated, active, email-verified app user. Sets req.user. */
async function requireUser(req, _res, next) {
  try {
    const token = bearer(req);
    if (!token) throw new ApiError(401, 'Please log in', 'UNAUTHENTICATED');
    let p;
    try { p = verifyUserToken(token); } catch (_) { throw new ApiError(401, 'Session expired. Please log in again.', 'UNAUTHENTICATED'); }
    const user = await db.one('SELECT Id, FullName, Email, Phone, ProfilePicture, EmailVerified, Status, ChatBlockedUntil FROM Users WHERE Id=@id', { id: p.sub });
    if (!user) throw new ApiError(401, 'Account not found', 'UNAUTHENTICATED');
    if (user.Status !== 'Active') throw new ApiError(403, `Your account is ${user.Status.toLowerCase()}. Contact support.`, 'ACCOUNT_' + user.Status.toUpperCase());
    if (!user.EmailVerified && !req.allowUnverified) throw new ApiError(403, 'Please verify your email first', 'EMAIL_NOT_VERIFIED');
    req.user = user;
    next();
  } catch (e) { next(e); }
}

/** Same as requireUser but lets an unverified user through (used by the verification endpoints). */
function requireUserAllowUnverified(req, res, next) {
  req.allowUnverified = true;
  return requireUser(req, res, next);
}

/** Loads req.provider for the logged-in user (any status). */
async function loadProvider(req, _res, next) {
  try {
    let p = await db.one('SELECT * FROM Providers WHERE UserId=@uid', { uid: req.user.Id });
    if (p && p.Status === 'TemporarilyBlocked' && p.BlockedUntil && new Date(p.BlockedUntil) < new Date()) {
      p = await db.one(`UPDATE Providers SET Status='Approved', BlockedUntil=NULL, UpdatedAt=SYSUTCDATETIME()
                        OUTPUT INSERTED.* WHERE Id=@id`, { id: p.Id });
    }
    if (!p) throw forbidden('You are not registered as a service provider', 'NOT_PROVIDER');
    req.provider = p;
    next();
  } catch (e) { next(e); }
}

function requireApprovedProvider(req, _res, next) {
  if (!req.provider || req.provider.Status !== 'Approved') {
    return next(forbidden(`Your provider account is ${req.provider ? req.provider.Status : 'not registered'}`, 'PROVIDER_NOT_APPROVED'));
  }
  next();
}

async function requireAdmin(req, _res, next) {
  try {
    const token = bearer(req);
    if (!token) throw new ApiError(401, 'Admin login required', 'UNAUTHENTICATED');
    let p;
    try { p = verifyAdminToken(token); } catch (_) { throw new ApiError(401, 'Admin session expired', 'UNAUTHENTICATED'); }
    const admin = await db.one('SELECT Id, FullName, Email, PasswordHash, IsActive FROM Admins WHERE Id=@id', { id: p.sub });
    if (!admin || !admin.IsActive) throw new ApiError(401, 'Admin account disabled', 'UNAUTHENTICATED');
    req.admin = admin;
    next();
  } catch (e) { next(e); }
}

/** Sensitive admin actions require the admin password again (header X-Admin-Password). */
async function requireAdminReauth(req, _res, next) {
  try {
    const pw = req.headers['x-admin-password'];
    if (!pw || !(await bcrypt.compare(String(pw), req.admin.PasswordHash))) {
      throw new ApiError(401, 'Please confirm your admin password', 'REAUTH_REQUIRED');
    }
    next();
  } catch (e) { next(e); }
}

module.exports = {
  signUser, signAdmin, verifyUserToken, verifyAdminToken, bearer,
  requireUser, requireUserAllowUnverified, loadProvider, requireApprovedProvider, requireAdmin, requireAdminReauth,
};
