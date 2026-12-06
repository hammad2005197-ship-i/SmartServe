'use strict';
require('dotenv').config();

const bool = (v, d = false) => (v === undefined || v === '' ? d : String(v).toLowerCase() === 'true');

const config = {
  port: Number(process.env.PORT || 3000),
  demoMode: bool(process.env.DEMO_MODE, true),
  jwtSecret: process.env.JWT_SECRET,
  adminJwtSecret: process.env.ADMIN_JWT_SECRET,
  db: {
    server: process.env.DB_SERVER,
    database: process.env.DB_NAME,
    user: process.env.DB_USER,
    password: process.env.DB_PASSWORD,
    port: process.env.DB_PORT ? Number(process.env.DB_PORT) : undefined,
    options: {
      instanceName: process.env.DB_INSTANCE || undefined,
      encrypt: bool(process.env.DB_ENCRYPT, true),
      trustServerCertificate: bool(process.env.DB_TRUST_CERT, false),
    },
    pool: { max: 10, min: 0, idleTimeoutMillis: 30000 },
        connectionTimeout: 60000,
    requestTimeout: 60000,
  },
  storage: {
    connectionString: process.env.AZURE_STORAGE_CONNECTION_STRING || '',
    container: process.env.AZURE_STORAGE_CONTAINER || 'smartserve-private',
  },
  smtp: {
    host: process.env.SMTP_HOST,
    port: Number(process.env.SMTP_PORT || 587),
    secure: bool(process.env.SMTP_SECURE, false),
    user: process.env.SMTP_USER,
    pass: process.env.SMTP_PASS,
    from: process.env.MAIL_FROM || 'Smart Serve <no-reply@smartserve.app>',
  },
  googleClientId: process.env.GOOGLE_CLIENT_ID || '',
  firebase: {
    path: process.env.FIREBASE_SERVICE_ACCOUNT_PATH || '',
    json: process.env.FIREBASE_SERVICE_ACCOUNT_JSON || '',
  },
  ai: {
    provider: (process.env.AI_PROVIDER || '').toLowerCase(),
    url: process.env.AI_API_URL || '',
    key: process.env.AI_API_KEY || '',
    model: process.env.AI_MODEL || '',
  },
  corsOrigin: process.env.CORS_ORIGIN || '*',
};

if (!config.jwtSecret || config.jwtSecret.length < 32 || !config.adminJwtSecret || config.adminJwtSecret.length < 32) {
  if (config.demoMode) {
    // eslint-disable-next-line no-console
    console.warn('[config] JWT secrets missing/short — using random secrets for this run (DEMO). Sessions reset on restart.');
    const crypto = require('crypto');
    config.jwtSecret = config.jwtSecret && config.jwtSecret.length >= 32 ? config.jwtSecret : crypto.randomBytes(48).toString('hex');
    config.adminJwtSecret = config.adminJwtSecret && config.adminJwtSecret.length >= 32 ? config.adminJwtSecret : crypto.randomBytes(48).toString('hex');
  } else {
    throw new Error('JWT_SECRET and ADMIN_JWT_SECRET must be set (32+ chars) when DEMO_MODE=false');
  }
}

module.exports = config;
