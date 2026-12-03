const http = require('http');
const env = require('./config/env');
const { createPool, checkDatabaseConnection } = require('./config/db');
const { createApp } = require('./app');
const { attachSocketServer } = require('./socket');
const { ensureDefaultAdmin } = require('./services/seedAdmin');
const { seedKnowledgeBase } = require('./services/ragService');

async function start() {
  const pool = createPool();
  const app = createApp({ pool });
  const server = http.createServer(app);
  const io = attachSocketServer(server, { pool, corsOrigin: env.corsOrigin });
  app.locals.io = io;

  server.on('error', (err) => {
    if (err.code === 'EADDRINUSE') {
      console.error(
        `[Aegis] Port ${env.port} is already in use by another process.\n` +
          `        Stop it first (e.g. "lsof -ti :${env.port} | xargs kill") or run "npm run restart".`
      );
      process.exit(1);
    }
    console.error('[Aegis] Server error:', err.message);
    process.exit(1);
  });

  server.listen(env.port, () => {
    console.log(`[Aegis] Backend running on http://localhost:${env.port}`);
  });

  // Connect & seed PostgreSQL non-blockingly so transient cold-starts never crash boot
  const dbStatus = await checkDatabaseConnection(pool);
  if (!dbStatus.connected) {
    console.warn(
      `[Aegis] PostgreSQL not connected yet (${dbStatus.error}). Configure backend/.env and run "npm run db:migrate" when ready.`
    );
  } else {
    try {
      if (env.seedDefaultAdmin) await ensureDefaultAdmin(pool);
      await seedKnowledgeBase(pool);
      console.log('[Aegis] Connected to PostgreSQL (RAG knowledge base ready).');
    } catch (err) {
      console.warn('[Aegis] Connected to PostgreSQL, seed deferred:', err.message);
    }
  }
}

start();
