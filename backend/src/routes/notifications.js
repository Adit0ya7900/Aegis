const express = require('express');
const { requireAuth } = require('../middleware/auth');

const router = express.Router();

router.get('/', requireAuth, async (req, res, next) => {
  try {
    const pool = req.app.locals.pool;
    const { rows } = await pool.query(
      `SELECT n.*, hr.title AS request_title, hr.category, hr.urgency, hr.status AS request_status
       FROM notifications n
       LEFT JOIN help_requests hr ON hr.id = n.request_id
       WHERE n.user_id = $1
       ORDER BY n.created_at DESC
       LIMIT 100`,
      [req.user.id]
    );

    const unreadCount = rows.filter((n) => !n.is_read).length;
    return res.json({ notifications: rows, unread_count: unreadCount });
  } catch (err) {
    return next(err);
  }
});

router.patch('/:id/read', requireAuth, async (req, res, next) => {
  try {
    const pool = req.app.locals.pool;
    const { rows } = await pool.query(
      `UPDATE notifications
       SET is_read = TRUE
       WHERE id = $1 AND user_id = $2
       RETURNING *`,
      [req.params.id, req.user.id]
    );
    if (rows.length === 0) {
      return res.status(404).json({ error: 'Notification not found.' });
    }
    return res.json({ notification: rows[0] });
  } catch (err) {
    return next(err);
  }
});

router.patch('/read-all', requireAuth, async (req, res, next) => {
  try {
    const pool = req.app.locals.pool;
    await pool.query(
      `UPDATE notifications SET is_read = TRUE WHERE user_id = $1 AND is_read = FALSE`,
      [req.user.id]
    );
    return res.json({ ok: true });
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
