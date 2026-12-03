const fs = require('fs');
const path = require('path');
const { createPool } = require('../src/config/db');
const { ensureDefaultAdmin } = require('../src/services/seedAdmin');
const { seedKnowledgeBase } = require('../src/services/ragService');

async function migrate() {
  const pool = createPool();
  const schemaPath = path.join(__dirname, 'schema.sql');
  const sql = fs.readFileSync(schemaPath, 'utf8');

  try {
    console.log('Applying Aegis PostgreSQL schema...');
    await pool.query(sql);
    await ensureDefaultAdmin(pool);
    await seedKnowledgeBase(pool);
    console.log('PostgreSQL schema applied, RAG knowledge base & default admin seeded successfully.');
  } catch (err) {
    console.error('Failed to apply schema:', err.message);
    process.exitCode = 1;
  } finally {
    await pool.end();
  }
}

migrate();
