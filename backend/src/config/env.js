const path = require('path');
require('dotenv').config({ path: path.resolve(__dirname, '../../.env') });

const nodeEnv = process.env.NODE_ENV || 'development';
const DEV_JWT_SECRET = 'aegis-dev-secret-change-me';

if (nodeEnv === 'production') {
  const secret = process.env.JWT_SECRET || '';
  if (!secret || secret === DEV_JWT_SECRET || secret.startsWith('replace_with')) {
    throw new Error('JWT_SECRET must be set to a long random value when NODE_ENV=production');
  }
}

const env = {
  port: Number(process.env.PORT || 4000),
  nodeEnv,
  corsOrigin: process.env.CORS_ORIGIN || '*',
  jwtSecret: process.env.JWT_SECRET || DEV_JWT_SECRET,
  databaseUrl: process.env.DATABASE_URL || '',
  pgHost: process.env.PGHOST || 'localhost',
  pgPort: Number(process.env.PGPORT || 5432),
  pgDatabase: process.env.PGDATABASE || 'aegis',
  pgUser: process.env.PGUSER || 'postgres',
  pgPassword: process.env.PGPASSWORD || 'postgres',
  pgSsl: process.env.PGSSL === 'true',
  defaultHelpRadiusKm: Number(process.env.DEFAULT_HELP_RADIUS_KM || 5),
  maxUploadSizeMb: Number(process.env.MAX_UPLOAD_SIZE_MB || 50),
  smtpService: process.env.SMTP_SERVICE || '',
  smtpHost: process.env.SMTP_HOST || '',
  smtpPort: Number(process.env.SMTP_PORT || 587),
  smtpSecure: process.env.SMTP_SECURE === 'true',
  smtpUser: process.env.SMTP_USER || '',
  smtpPass: process.env.SMTP_PASS || '',
  smtpFrom: process.env.SMTP_FROM || '',
  smtpUseEthereal: process.env.SMTP_USE_ETHEREAL === 'true',
  // Default admin/admin account: on by default outside production, opt-in in production.
  seedDefaultAdmin:
    process.env.SEED_DEFAULT_ADMIN !== undefined
      ? process.env.SEED_DEFAULT_ADMIN === 'true'
      : nodeEnv !== 'production',
  geminiApiKey: process.env.GEMINI_API_KEY || '',
  enableOllama: process.env.ENABLE_OLLAMA === 'true',
  ollamaUrl: process.env.OLLAMA_URL || 'http://127.0.0.1:11434',
  ollamaModel: process.env.OLLAMA_MODEL || 'llama3:latest',
};

module.exports = env;
