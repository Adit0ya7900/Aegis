const { Pool } = require('pg');
const env = require('./env');

function createPool() {
  const sslConfig = env.pgSsl ? { rejectUnauthorized: false } : false;

  if (env.databaseUrl) {
    return new Pool({
      connectionString: env.databaseUrl,
      ssl: sslConfig,
    });
  }

  return new Pool({
    host: env.pgHost,
    port: env.pgPort,
    database: env.pgDatabase,
    user: env.pgUser,
    password: env.pgPassword,
    ssl: sslConfig,
  });
}

async function checkDatabaseConnection(pool) {
  try {
    await pool.query('SELECT 1');
    return { connected: true };
  } catch (err) {
    return { connected: false, error: err.message };
  }
}

module.exports = {
  createPool,
  checkDatabaseConnection,
};
