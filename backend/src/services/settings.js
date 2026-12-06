'use strict';
const db = require('../db');
const { isFreeModeActive } = require('./commission');

async function getAll() {
  const rows = await db.query('SELECT [Key], [Value] FROM PlatformSettings');
  const s = Object.fromEntries(rows.map((r) => [r.Key, r.Value]));
  const c = await db.one('SELECT TOP 1 Percentage FROM CommissionSettings ORDER BY Id DESC');
  s.CommissionPercent = c ? Number(c.Percentage) : 10;
  s.freeModeActive = isFreeModeActive(s);
  return s;
}

async function set(key, value, adminId) {
  await db.query(
    `MERGE PlatformSettings AS t USING (SELECT @key AS [Key]) AS s ON t.[Key] = s.[Key]
     WHEN MATCHED THEN UPDATE SET [Value]=@value, UpdatedBy=@adminId, UpdatedAt=SYSUTCDATETIME()
     WHEN NOT MATCHED THEN INSERT ([Key],[Value],UpdatedBy) VALUES (@key,@value,@adminId);`,
    { key, value: String(value), adminId },
  );
}

module.exports = { getAll, set };
