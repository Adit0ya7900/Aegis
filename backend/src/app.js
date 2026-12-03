const fs = require('fs');
const path = require('path');
const express = require('express');
const cors = require('cors');
const env = require('./config/env');
const { checkDatabaseConnection } = require('./config/db');
const { uploadRoot } = require('./middleware/upload');

const authRoutes = require('./routes/auth');
const requestRoutes = require('./routes/requests');
const chatRoutes = require('./routes/chat');
const notificationRoutes = require('./routes/notifications');

function createApp({ pool, io = null } = {}) {
  const app = express();

  app.locals.pool = pool;
  app.locals.io = io;

  app.use(cors({ origin: env.corsOrigin }));
  app.use(express.json({ limit: '10mb' }));
  app.use(express.urlencoded({ extended: true }));

  app.use('/uploads', express.static(uploadRoot));

  const flutterWebDir = path.resolve(__dirname, '../../frontend/build/web');
  if (fs.existsSync(path.join(flutterWebDir, 'index.html'))) {
    app.use(
      express.static(flutterWebDir, {
        setHeaders: (res, filePath) => {
          if (
            filePath.endsWith('index.html') ||
            filePath.endsWith('flutter_bootstrap.js') ||
            filePath.endsWith('main.dart.js')
          ) {
            res.setHeader('Cache-Control', 'no-store, no-cache, must-revalidate');
          }
        },
      })
    );
  } else {
    app.use(express.static(path.resolve(__dirname, '../public')));
  }

  app.get('/health', async (req, res) => {
    const dbStatus = pool ? await checkDatabaseConnection(pool) : { connected: false };
    res.json({
      service: 'aegis-backend',
      status: 'ok',
      database: dbStatus,
      default_radius_km: env.defaultHelpRadiusKm,
    });
  });

  app.use('/api/auth', authRoutes);
  app.use('/api/requests', requestRoutes);
  app.use('/api/chat', chatRoutes);
  app.use('/api/notifications', notificationRoutes);

  app.use((err, req, res, next) => {
    console.error(err);
    const status = err.status || 500;
    res.status(status).json({
      error: err.message || 'Internal server error',
    });
  });

  return app;
}

module.exports = {
  createApp,
};
