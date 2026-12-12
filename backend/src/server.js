'use strict';
/** Long-running server (Azure App Service / local): REST API + Socket.IO live chat. */
const http = require('http');
const config = require('./config');
const db = require('./db');
const storage = require('./services/storage');
const notifyService = require('./services/notify');
const { attachSocket } = require('./socket');
const { app, chatRouter } = require('./app');
const server = http.createServer(app);
const io = attachSocket(server, config.corsOrigin);
notifyService.setIo(io);
chatRouter.setIo(io);

(async () => {
  await storage.init();
  try {
    await db.getPool();
    console.log('[db] connected');
  } catch (e) {
    console.error('[db] could not connect — check DB_* values in .env:', e.message);
  }
  server.listen(config.port, '0.0.0.0', () => {
    console.log(`Smart Serve API running on http://localhost:${config.port}  (demo mode: ${config.demoMode})`);
  });
})();
