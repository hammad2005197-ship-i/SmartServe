'use strict';

class ApiError extends Error {
  constructor(status, message, code) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

const bad = (msg, code) => new ApiError(400, msg, code);
const forbidden = (msg = 'You do not have permission for this action', code) => new ApiError(403, msg, code);
const notFound = (msg = 'Not found') => new ApiError(404, msg);

/** Wraps async route handlers so errors reach the error middleware. */
const ah = (fn) => (req, res, next) => Promise.resolve(fn(req, res, next)).catch(next);

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;
const PHONE_RE = /^(\+92|0092|0)3\d{9}$/;            // Pakistani mobile
const CNIC_RE = /^\d{5}-\d{7}-\d$/;

function str(v, { name, min = 0, max = 1000, required = true } = {}) {
  if (v === undefined || v === null || String(v).trim() === '') {
    if (required) throw bad(`${name} is required`);
    return null;
  }
  const s = String(v).trim();
  if (s.length < min) throw bad(`${name} must be at least ${min} characters`);
  if (s.length > max) throw bad(`${name} must be at most ${max} characters`);
  return s;
}

function num(v, { name, min = -Infinity, max = Infinity, required = true } = {}) {
  if (v === undefined || v === null || v === '') {
    if (required) throw bad(`${name} is required`);
    return null;
  }
  const n = Number(v);
  if (!Number.isFinite(n)) throw bad(`${name} must be a number`);
  if (n < min || n > max) throw bad(`${name} must be between ${min} and ${max}`);
  return n;
}

function oneOf(v, list, name) {
  if (!list.includes(v)) throw bad(`${name} must be one of: ${list.join(', ')}`);
  return v;
}

function normalizePhone(p) {
  if (!p) return null;
  const s = String(p).replace(/[\s-]/g, '');
  if (!PHONE_RE.test(s)) throw bad('Enter a valid Pakistani mobile number, e.g. 03001234567');
  return '0' + s.slice(-10);
}

function passwordOk(p) {
  if (!p || p.length < 8 || !/[A-Za-z]/.test(p) || !/\d/.test(p)) {
    throw bad('Password must be at least 8 characters and contain letters and numbers');
  }
  return p;
}

module.exports = { ApiError, bad, forbidden, notFound, ah, EMAIL_RE, CNIC_RE, str, num, oneOf, normalizePhone, passwordOk };
