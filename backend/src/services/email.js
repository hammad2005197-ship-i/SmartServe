'use strict';
const config = require('../config');

let transporter = null;
function smtpConfigured() {
  return Boolean(config.smtp.host && config.smtp.user && config.smtp.pass);
}
function getTransporter() {
  if (!transporter) {
    const nodemailer = require('nodemailer');
    transporter = nodemailer.createTransport({
      host: config.smtp.host,
      port: config.smtp.port,
      secure: config.smtp.secure,
      auth: { user: config.smtp.user, pass: config.smtp.pass },
    });
  }
  return transporter;
}

function template(title, code, line) {
  return `
  <div style="font-family:Arial,sans-serif;background:#F7F9FC;padding:24px">
    <div style="max-width:480px;margin:auto;background:#fff;border-radius:16px;padding:28px;border:1px solid #E3EAF3">
      <h2 style="color:#142B4A;margin:0 0 8px">Smart Serve</h2>
      <p style="color:#142B4A;font-size:16px;margin:0 0 16px">${title}</p>
      <div style="background:#EAF3FF;color:#2878D0;font-size:32px;letter-spacing:8px;text-align:center;padding:16px;border-radius:12px;font-weight:bold">${code}</div>
      <p style="color:#5A6B82;font-size:13px;margin-top:16px">${line}</p>
    </div>
  </div>`;
}

/**
 * Sends a 6-digit code. Returns true if a real email was sent.
 * In demo mode (or when SMTP is not configured) the code is printed to the console.
 */
async function sendCode(to, code, purpose) {
  const subject = purpose === 'reset' ? 'Smart Serve password reset code' : 'Verify your Smart Serve email';
  const title = purpose === 'reset' ? 'Use this code to reset your password:' : 'Use this code to verify your email address:';
  if (!smtpConfigured()) {
    console.log(`[email:DEMO] ${purpose} code for ${to}: ${code}`);
    return false;
  }
  await getTransporter().sendMail({
    from: config.smtp.from,
    to,
    subject,
    text: `${title} ${code}\nThe code expires in 10 minutes. If you did not request this, ignore this email.`,
    html: template(title, code, 'The code expires in 10 minutes. If you did not request this, you can ignore this email.'),
  });
  return true;
}

module.exports = { sendCode, smtpConfigured };
