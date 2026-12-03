const express = require('express');
const { requireAuth } = require('../middleware/auth');
const { postRagSuggestionToChat } = require('../services/ragService');

const router = express.Router();

async function ensureChatParticipant(pool, requestId, userId) {
  const res = await pool.query(
    `SELECT
       (hr.requester_id = $2) AS is_requester,
       EXISTS (
         SELECT 1 FROM help_responses r
         WHERE r.request_id = $1 AND r.helper_id = $2 AND r.status IN ('coming', 'arrived', 'completed')
       ) AS is_helper
     FROM help_requests hr
     WHERE hr.id = $1`,
    [requestId, userId]
  );

  if (res.rows.length === 0) {
    return { exists: false, allowed: false };
  }
  const row = res.rows[0];
  return {
    exists: true,
    allowed: Boolean(row.is_requester || row.is_helper),
  };
}

router.get('/:requestId/messages', requireAuth, async (req, res, next) => {
  try {
    const pool = req.app.locals.pool;
    const { requestId } = req.params;

    const access = await ensureChatParticipant(pool, requestId, req.user.id);
    if (!access.exists) {
      return res.status(404).json({ error: 'Help request not found.' });
    }
    if (!access.allowed) {
      return res.status(403).json({
        error: 'Tap "I\'m Coming to Help" first to join the coordination chatbox.',
      });
    }

    const { rows } = await pool.query(
      `SELECT cm.*,
              CASE WHEN cm.message_type = 'rag_suggestion'
                   THEN 'Aegis Care Guide (RAG)'
                   ELSE u.full_name END AS sender_name,
              CASE WHEN cm.message_type = 'rag_suggestion'
                   THEN 'assistant'
                   ELSE u.role END AS sender_role
       FROM chat_messages cm
       JOIN users u ON u.id = cm.sender_id
       WHERE cm.request_id = $1
       ORDER BY cm.created_at ASC`,
      [requestId]
    );

    return res.json({ messages: rows });
  } catch (err) {
    return next(err);
  }
});

router.post('/:requestId/messages', requireAuth, async (req, res, next) => {
  try {
    const pool = req.app.locals.pool;
    const io = req.app.locals.io;
    const { requestId } = req.params;
    const { message_text: messageText, message_type: messageType = 'text' } = req.body || {};

    const trimmed = typeof messageText === 'string' ? messageText.trim() : '';
    if (!trimmed) {
      return res.status(400).json({ error: 'Message text cannot be empty.' });
    }

    const access = await ensureChatParticipant(pool, requestId, req.user.id);
    if (!access.exists) {
      return res.status(404).json({ error: 'Help request not found.' });
    }
    if (!access.allowed) {
      return res.status(403).json({
        error: 'Tap "I\'m Coming to Help" first to join the coordination chatbox.',
      });
    }

    const allowedType = ['text', 'location_ping'].includes(messageType) ? messageType : 'text';
    const insertRes = await pool.query(
      `INSERT INTO chat_messages (request_id, sender_id, message_text, message_type)
       VALUES ($1, $2, $3, $4)
       RETURNING *`,
      [requestId, req.user.id, trimmed, allowedType]
    );

    const fullMessage = {
      ...insertRes.rows[0],
      sender_name: req.user.fullName,
      sender_role: req.user.role,
    };

    if (io) {
      io.to(`request:${requestId}`).emit('chat_message', fullMessage);
    }

    // If the requester is waiting alone (no active helpers yet) and sends a text message,
    // automatically provide a simple-text RAG Care Guide suggestion in reply.
    let autoRagMessage = null;
    if (allowedType === 'text') {
      const stateRes = await pool.query(
        `SELECT hr.requester_id, hr.title, hr.description, hr.category, hr.urgency,
                (SELECT COUNT(*)::int FROM help_responses r
                 WHERE r.request_id = hr.id AND r.status IN ('coming', 'arrived')) AS active_helpers
         FROM help_requests hr
         WHERE hr.id = $1`,
        [requestId]
      );
      const hr = stateRes.rows[0];
      if (hr && hr.requester_id === req.user.id && Number(hr.active_helpers || 0) === 0) {
        const ragRes = await postRagSuggestionToChat({
          pool,
          io,
          requestId,
          authorUserId: req.user.id,
          query: `${trimmed} ${trimmed} ${hr.title} ${hr.description || ''}`.trim(),
          category: hr.category || 'health',
          urgency: hr.urgency || 'high',
        });
        autoRagMessage = ragRes.message;
      }
    }

    return res.status(201).json({
      message: fullMessage,
      ...(autoRagMessage ? { rag_reply: autoRagMessage } : {}),
    });
  } catch (err) {
    return next(err);
  }
});

/**
 * Generates an on-demand RAG suggestion in the chatbox while further help is on the way.
 */
router.post('/:requestId/rag-suggest', requireAuth, async (req, res, next) => {
  try {
    const pool = req.app.locals.pool;
    const io = req.app.locals.io;
    const { requestId } = req.params;
    const { question } = req.body || {};

    const access = await ensureChatParticipant(pool, requestId, req.user.id);
    if (!access.exists) {
      return res.status(404).json({ error: 'Help request not found.' });
    }
    if (!access.allowed) {
      return res.status(403).json({
        error: 'Join this help request first to ask the Aegis Care Guide.',
      });
    }

    const reqRes = await pool.query(
      'SELECT title, description, category, urgency FROM help_requests WHERE id = $1',
      [requestId]
    );
    const hr = reqRes.rows[0] || {};
    const combinedQuery = [question, question, hr.title, hr.description]
      .filter(Boolean)
      .join(' ');

    const result = await postRagSuggestionToChat({
      pool,
      io,
      requestId,
      authorUserId: req.user.id,
      query: combinedQuery,
      category: hr.category || 'health',
      urgency: hr.urgency || 'high',
    });

    return res.status(201).json(result);
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
module.exports.ensureChatParticipant = ensureChatParticipant;
