'use strict';
/**
 * Vercel entry point. Vercel runs this as a serverless function for every request.
 * Socket.IO (live chat) cannot run here; messages still send and load through REST.
 */
const storage = require('../src/services/storage');
const { app } = require('../src/app');

let ready = null;
module.exports = async (req, res) => {
  if (!ready) ready = storage.init().catch((e) => { ready = null; throw e; });
  try { await ready; } catch (e) {
    console.error('[storage]', e.message);
  }
  return app(req, res);
};
