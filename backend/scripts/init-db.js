'use strict';
/**
 * Creates all tables (database/schema.sql) and loads seed data (database/seed.sql).
 * Usage:  npm run db:init
 */
const fs = require('fs');
const path = require('path');
const db = require('../src/db');

async function runFile(file) {
  const sqlText = fs.readFileSync(path.join(__dirname, '..', '..', 'database', file), 'utf8');
  // split on GO lines if present, otherwise run as one batch
  const batches = sqlText.split(/^\s*GO\s*$/im).filter((b) => b.trim());
  for (const b of batches) await db.query(b);
  console.log(`✔ ${file}`);
}

(async () => {
  try {
    const exists = await db.one("SELECT 1 AS ok FROM sys.tables WHERE name='Users'");
    if (exists) {
      console.log('Tables already exist — skipping schema. (Drop the database to start fresh.)');
    } else {
      await runFile('schema.sql');
      await runFile('seed.sql');
    }
    console.log('Database ready. Next: npm run create-admin');
    process.exit(0);
  } catch (e) {
    console.error('Database init failed:', e.message);
    process.exit(1);
  }
})();
