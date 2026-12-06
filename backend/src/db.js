'use strict';
const sql = require('mssql');
const config = require('./config');

let poolPromise = null;

function getPool() {
  if (!poolPromise) {
    poolPromise = new sql.ConnectionPool(config.db).connect().catch((err) => {
      poolPromise = null;
      throw err;
    });
  }
  return poolPromise;
}

function bind(request, params = {}) {
  for (const [k, v] of Object.entries(params)) request.input(k, v === undefined ? null : v);
  return request;
}

/** Runs a parameterised query. Use @name placeholders. Returns recordset rows. */
async function query(text, params) {
  const pool = await getPool();
  const result = await bind(pool.request(), params).query(text);
  return result.recordset || [];
}

async function one(text, params) {
  const rows = await query(text, params);
  return rows[0] || null;
}

/** Runs fn inside a SERIALIZABLE transaction. fn receives { query, one }. */
async function withTransaction(fn) {
  const pool = await getPool();
  const tx = new sql.Transaction(pool);
  await tx.begin(sql.ISOLATION_LEVEL.SERIALIZABLE);
  const q = async (text, params) => (await bind(new sql.Request(tx), params).query(text)).recordset || [];
  try {
    const out = await fn({ query: q, one: async (t, p) => (await q(t, p))[0] || null });
    await tx.commit();
    return out;
  } catch (err) {
    try { await tx.rollback(); } catch (_) { /* already rolled back */ }
    throw err;
  }
}

module.exports = { sql, getPool, query, one, withTransaction };
