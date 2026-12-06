'use strict';
const db = require('../db');

async function audit(adminId, action, targetType, targetId, details) {
  try {
    await db.query(
      `INSERT INTO AdminAuditLogs (AdminId, Action, TargetType, TargetId, Details)
       VALUES (@adminId, @action, @targetType, @targetId, @details)`,
      { adminId, action, targetType, targetId, details: details ? JSON.stringify(details) : null },
    );
  } catch (e) {
    console.error('[audit] failed:', e.message);
  }
}

module.exports = { audit };
