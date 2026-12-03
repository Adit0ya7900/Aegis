const bcrypt = require('bcryptjs');

async function ensureDefaultAdmin(pool) {
  const existing = await pool.query('SELECT id FROM users WHERE email = $1', ['admin']);
  if (existing.rows.length > 0) {
    await pool.query(
      'UPDATE users SET is_email_verified = TRUE WHERE email = $1',
      ['admin']
    );
    return existing.rows[0];
  }

  const passwordHash = await bcrypt.hash('admin', 10);
  const inserted = await pool.query(
    `INSERT INTO users (
       email, password_hash, full_name, role,
       is_email_verified, is_available_to_help, latitude, longitude, last_location_at
     )
     VALUES ($1, $2, $3, 'ngo_coordinator', TRUE, TRUE, 28.6139, 77.2090, NOW())
     ON CONFLICT (email) DO NOTHING
     RETURNING *`,
    ['admin', passwordHash, 'Admin']
  );
  return inserted.rows[0] || null;
}

module.exports = {
  ensureDefaultAdmin,
};
