'use strict';
const http = require('http');
const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const config = require('./config');
const db = require('./db');
const storage = require('./services/storage');
const notifyService = require('./services/notify');
const { attachSocket } = require('./socket');
const { ApiError } = require('./utils');

const app = express();
app.set('trust proxy', 1); // Azure App Service sits behind a proxy
app.use(helmet());
app.use(cors({ origin: config.corsOrigin }));
app.use(express.json({ limit: '1mb' }));

app.get('/', (_req, res) => res.json({ name: 'Smart Serve API', status: 'ok', demoMode: config.demoMode }));
app.get('/api/health', async (_req, res) => {
  try {
    await db.query('SELECT 1 AS ok');
    res.json({ status: 'ok', database: 'connected', demoMode: config.demoMode });
  } catch (e) {
    res.status(503).json({ status: 'error', database: 'unreachable', detail: config.demoMode ? e.message : undefined });
  }
});

const misc = require('./routes/misc');
const chatRouter = require('./routes/chat');
app.use('/api/auth', require('./routes/auth'));
app.use('/api/users', require('./routes/users'));
app.use('/api/categories', require('./routes/categories'));
app.use('/api/providers', require('./routes/providers'));
app.use('/api/orders', require('./routes/orders'));
app.use('/api/chats', chatRouter);
app.use('/api/reviews', misc.reviews);
app.use('/api/complaints', misc.complaints);
app.use('/api/notifications', misc.notifications);
app.use('/api/ai', misc.aiRouter);
app.use('/api/terms', misc.terms);
app.use('/api/app-settings', misc.appSettings);
app.use('/api/wallet', require('./routes/wallet'));
app.use('/api/admin', require('./routes/admin'));
app.use('/api/files', require('./routes/files'));

app.use((_req, _res, next) => next(new ApiError(404, 'Endpoint not found')));

// eslint-disable-next-line no-unused-vars
app.use((err, _req, res, _next) => {
  if (err.code === 'LIMIT_FILE_SIZE') return res.status(400).json({ error: 'Each image must be smaller than 5 MB', code: 'FILE_TOO_LARGE' });
  if (err.type === 'entity.parse.failed') return res.status(400).json({ error: 'Invalid JSON body' });
  const status = err.status || 500;
  if (status >= 500) console.error('[error]', err);
  res.status(status).json({
    error: status >= 500 && !config.demoMode ? 'Something went wrong. Please try again.' : err.message,
    code: err.code || undefined,
  });
});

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
