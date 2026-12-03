const express = require('express');
const env = require('../config/env');
const { requireAuth } = require('../middleware/auth');
const { uploadHelpMedia, resolveMediaCategory } = require('../middleware/upload');
const { isValidCoordinate, parseCoordinate } = require('../utils/geo');
const {
  notifyNearbyUsers,
  notifyHelperJoined,
} = require('../services/notificationService');
const { postRagSuggestionToChat } = require('../services/ragService');

const router = express.Router();

const ALLOWED_OUTCOMES = new Set(['helped', 'completed', 'referred_to_clinic', 'partial_aid']);

async function saveHelpCompletionRecord({
  pool,
  helpRequest,
  completedByUserId,
  outcome = 'helped',
  resolutionNotes = null,
}) {
  const helpersRes = await pool.query(
    `SELECT helper_id FROM help_responses
     WHERE request_id = $1 AND status IN ('coming', 'arrived', 'completed')
     ORDER BY created_at ASC`,
    [helpRequest.id]
  );
  const helperIds = helpersRes.rows.map((r) => r.helper_id);
  const primaryHelperId = helperIds.length > 0 ? helperIds[0] : null;
  const createdMs = new Date(helpRequest.created_at).getTime();
  const responseTimeMinutes = Number.isFinite(createdMs)
    ? Math.max(1, Math.round((Date.now() - createdMs) / 60000))
    : null;
  const chosenOutcome = ALLOWED_OUTCOMES.has(outcome) ? outcome : 'helped';

  const insertRes = await pool.query(
    `INSERT INTO help_completions (
       request_id, requester_id, primary_helper_id, helper_ids, helpers_count,
       outcome, resolution_notes, response_time_minutes, completed_by
     )
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
     ON CONFLICT (request_id)
     DO UPDATE SET
       primary_helper_id = COALESCE(EXCLUDED.primary_helper_id, help_completions.primary_helper_id),
       helper_ids = EXCLUDED.helper_ids,
       helpers_count = EXCLUDED.helpers_count,
       outcome = EXCLUDED.outcome,
       resolution_notes = COALESCE(EXCLUDED.resolution_notes, help_completions.resolution_notes),
       completed_by = EXCLUDED.completed_by,
       completed_at = NOW()
     RETURNING *`,
    [
      helpRequest.id,
      helpRequest.requester_id,
      primaryHelperId,
      helperIds,
      helperIds.length,
      chosenOutcome,
      resolutionNotes ? String(resolutionNotes).trim() : null,
      responseTimeMinutes,
      completedByUserId,
    ]
  );

  return insertRes.rows[0];
}

const ALLOWED_CATEGORIES = new Set([
  'health',
  'food_water',
  'shelter',
  'rescue',
  'supplies',
  'other',
]);
const ALLOWED_URGENCIES = new Set(['critical', 'high', 'medium']);
const ALLOWED_RESPONSE_STATUSES = new Set(['coming', 'arrived', 'completed', 'cancelled']);
const ALLOWED_REQUEST_STATUSES = new Set(['open', 'in_progress', 'resolved', 'cancelled']);

function handleMediaUpload(req, res, next) {
  uploadHelpMedia.single('media')(req, res, (err) => {
    if (err) {
      return res.status(400).json({ error: err.message || 'Media upload failed.' });
    }
    return next();
  });
}

/**
 * Create a new help request with GPS coordinates + optional audio/video help message.
 * Automatically notifies users within 5 km (or specified radius up to 25 km).
 */
router.post('/', requireAuth, handleMediaUpload, async (req, res, next) => {
  try {
    const pool = req.app.locals.pool;
    const io = req.app.locals.io;
    const {
      title,
      description = '',
      category = 'health',
      urgency = 'high',
      latitude,
      longitude,
      location_label: locationLabel = null,
      radius_km: rawRadius,
    } = req.body || {};

    const trimmedTitle = typeof title === 'string' ? title.trim() : '';
    if (trimmedTitle.length < 3) {
      return res.status(400).json({ error: 'Please provide a short title for the help needed.' });
    }

    const lat = parseCoordinate(latitude);
    const lon = parseCoordinate(longitude);
    if (!isValidCoordinate(lat, lon)) {
      return res.status(400).json({ error: 'Valid GPS coordinates (latitude, longitude) are required.' });
    }

    const chosenCategory = ALLOWED_CATEGORIES.has(category) ? category : 'health';
    const chosenUrgency = ALLOWED_URGENCIES.has(urgency) ? urgency : 'high';
    const parsedRadius = Number(rawRadius || env.defaultHelpRadiusKm);
    const radiusKm = Number.isFinite(parsedRadius)
      ? Math.min(Math.max(parsedRadius, 0.5), 25)
      : env.defaultHelpRadiusKm;

    let mediaType = 'none';
    let mediaUrl = null;
    let mediaMimeType = null;

    if (req.file) {
      const resolved = resolveMediaCategory(req.file.mimetype, req.file.originalname);
      if (resolved) {
        mediaType = resolved;
        mediaUrl = `/uploads/${resolved}/${req.file.filename}`;
        mediaMimeType = req.file.mimetype;
      }
    }

    const insertRes = await pool.query(
      `INSERT INTO help_requests (
         requester_id, title, description, category, urgency,
         latitude, longitude, location_label, radius_km,
         media_type, media_url, media_mime_type
       )
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)
       RETURNING *`,
      [
        req.user.id,
        trimmedTitle,
        String(description || '').trim(),
        chosenCategory,
        chosenUrgency,
        lat,
        lon,
        locationLabel ? String(locationLabel).trim() : null,
        radiusKm,
        mediaType,
        mediaUrl,
        mediaMimeType,
      ]
    );

    const request = insertRes.rows[0];

    // Also update requester's latest GPS position
    await pool.query(
      `UPDATE users SET latitude = $1, longitude = $2, last_location_at = NOW(), updated_at = NOW()
       WHERE id = $3`,
      [lat, lon, req.user.id]
    );

    // Seed initial system message in the help request chatbox
    await pool.query(
      `INSERT INTO chat_messages (request_id, sender_id, message_text, message_type)
       VALUES ($1, $2, $3, 'system')`,
      [
        request.id,
        req.user.id,
        `${req.user.fullName} requested ${chosenCategory.replace('_', ' ')} help within ${radiusKm} km.`,
      ]
    );

    // Send immediate RAG safety/first-aid suggestion while further help is on the way
    const ragSuggestion = await postRagSuggestionToChat({
      pool,
      io,
      requestId: request.id,
      authorUserId: req.user.id,
      query: `${trimmedTitle} ${description || ''}`.trim(),
      category: chosenCategory,
      urgency: chosenUrgency,
      preferFastImmediate: true,
    });

    const notificationSummary = await notifyNearbyUsers({
      pool,
      io,
      request,
      requesterName: req.user.fullName,
    });

    return res.status(201).json({
      request: {
        ...request,
        requester_name: req.user.fullName,
        distance_km: 0,
        helpers_count: 0,
      },
      notified_nearby_count: notificationSummary.notifiedCount,
      rag_suggestion: ragSuggestion.message,
    });
  } catch (err) {
    return next(err);
  }
});

/**
 * Fetch active help requests within 5 km (or ?radius_km=) of the given GPS location.
 */
router.get('/nearby', requireAuth, async (req, res, next) => {
  try {
    const pool = req.app.locals.pool;
    let lat = parseCoordinate(req.query.lat);
    let lon = parseCoordinate(req.query.lon);

    if (!isValidCoordinate(lat, lon)) {
      const userRes = await pool.query('SELECT latitude, longitude FROM users WHERE id = $1', [
        req.user.id,
      ]);
      const userRow = userRes.rows[0];
      if (!userRow || !isValidCoordinate(userRow.latitude, userRow.longitude)) {
        return res.status(400).json({
          error: 'GPS coordinates are required. Pass lat & lon or update your location first.',
        });
      }
      lat = userRow.latitude;
      lon = userRow.longitude;
    }

    const parsedRadius = Number(req.query.radius_km || env.defaultHelpRadiusKm);
    const radiusKm = Number.isFinite(parsedRadius)
      ? Math.min(Math.max(parsedRadius, 0.5), 25)
      : env.defaultHelpRadiusKm;

    const category =
      req.query.category && ALLOWED_CATEGORIES.has(req.query.category) ? req.query.category : null;

    const params = [lat, lon, radiusKm, req.user.id];
    let categoryFilter = '';
    if (category) {
      params.push(category);
      categoryFilter = `AND hr.category = $${params.length}`;
    }

    const query = `
      SELECT hr.*,
             u.full_name AS requester_name,
             u.phone AS requester_phone,
             u.role AS requester_role,
             haversine_km(hr.latitude, hr.longitude, $1, $2) AS distance_km,
             COALESCE(hc.helpers_count, 0)::int AS helpers_count,
             EXISTS (
               SELECT 1 FROM help_responses my_resp
               WHERE my_resp.request_id = hr.id
                 AND my_resp.helper_id = $4
                 AND my_resp.status IN ('coming', 'arrived')
             ) AS i_am_helping
      FROM help_requests hr
      JOIN users u ON u.id = hr.requester_id
      LEFT JOIN (
        SELECT request_id, COUNT(*) AS helpers_count
        FROM help_responses
        WHERE status IN ('coming', 'arrived')
        GROUP BY request_id
      ) hc ON hc.request_id = hr.id
      WHERE hr.status IN ('open', 'in_progress')
        AND haversine_km(hr.latitude, hr.longitude, $1, $2) <= LEAST(hr.radius_km, $3)
        ${categoryFilter}
      ORDER BY
        CASE hr.urgency WHEN 'critical' THEN 1 WHEN 'high' THEN 2 ELSE 3 END ASC,
        distance_km ASC,
        hr.created_at DESC
    `;

    const { rows } = await pool.query(query, params);
    return res.json({
      center: { latitude: lat, longitude: lon },
      radius_km: radiusKm,
      requests: rows.map((row) => ({
        ...row,
        distance_km: Number(Number(row.distance_km).toFixed(2)),
      })),
    });
  } catch (err) {
    return next(err);
  }
});

/**
 * Requests created by the current user or that the user is helping with.
 */
router.get('/mine', requireAuth, async (req, res, next) => {
  try {
    const pool = req.app.locals.pool;
    const { rows } = await pool.query(
      `SELECT hr.*,
              u.full_name AS requester_name,
              COALESCE(hc.helpers_count, 0)::int AS helpers_count,
              (hr.requester_id = $1) AS is_mine,
              EXISTS (
                SELECT 1 FROM help_responses my_resp
                WHERE my_resp.request_id = hr.id
                  AND my_resp.helper_id = $1
                  AND my_resp.status IN ('coming', 'arrived')
              ) AS i_am_helping
       FROM help_requests hr
       JOIN users u ON u.id = hr.requester_id
       LEFT JOIN (
         SELECT request_id, COUNT(*) AS helpers_count
         FROM help_responses
         WHERE status IN ('coming', 'arrived')
         GROUP BY request_id
       ) hc ON hc.request_id = hr.id
       WHERE hr.requester_id = $1
          OR EXISTS (
            SELECT 1 FROM help_responses r
            WHERE r.request_id = hr.id AND r.helper_id = $1
          )
       ORDER BY hr.created_at DESC`,
      [req.user.id]
    );
    return res.json({ requests: rows });
  } catch (err) {
    return next(err);
  }
});

/**
 * List saved records of completed / helped requests for the current user
 * (NGO coordinators see all records; regular members/volunteers see cases they participated in).
 */
router.get('/records/completed', requireAuth, async (req, res, next) => {
  try {
    const pool = req.app.locals.pool;
    const isCoordinator = req.user.role === 'ngo_coordinator';
    const whereClause = isCoordinator
      ? ''
      : 'WHERE (hc.requester_id = $1 OR hc.completed_by = $1 OR $1 = ANY(hc.helper_ids))';
    const params = isCoordinator ? [] : [req.user.id];

    const { rows } = await pool.query(
      `SELECT hc.*,
              hr.title, hr.category, hr.urgency, hr.location_label, hr.created_at AS requested_at,
              req_u.full_name AS requester_name,
              req_u.email AS requester_email,
              help_u.full_name AS primary_helper_name,
              comp_u.full_name AS completed_by_name
       FROM help_completions hc
       JOIN help_requests hr ON hr.id = hc.request_id
       JOIN users req_u ON req_u.id = hc.requester_id
       LEFT JOIN users help_u ON help_u.id = hc.primary_helper_id
       JOIN users comp_u ON comp_u.id = hc.completed_by
       ${whereClause}
       ORDER BY hc.completed_at DESC
       LIMIT 100`,
      params
    );
    return res.json({ records: rows });
  } catch (err) {
    return next(err);
  }
});

/**
 * Fetch detailed help request + list of helpers coming to help.
 */
router.get('/:id', requireAuth, async (req, res, next) => {
  try {
    const pool = req.app.locals.pool;
    const { id } = req.params;

    const reqRes = await pool.query(
      `SELECT hr.*,
              u.full_name AS requester_name,
              u.email AS requester_email,
              u.phone AS requester_phone,
              u.role AS requester_role
       FROM help_requests hr
       JOIN users u ON u.id = hr.requester_id
       WHERE hr.id = $1`,
      [id]
    );

    if (reqRes.rows.length === 0) {
      return res.status(404).json({ error: 'Help request not found.' });
    }

    const helpersRes = await pool.query(
      `SELECT r.*, u.full_name, u.email, u.phone, u.role
       FROM help_responses r
       JOIN users u ON u.id = r.helper_id
       WHERE r.request_id = $1
       ORDER BY r.created_at ASC`,
      [id]
    );

    const request = reqRes.rows[0];
    const helpers = helpersRes.rows;
    const completionRes = await pool.query(
      `SELECT hc.*, comp_u.full_name AS completed_by_name
       FROM help_completions hc
       JOIN users comp_u ON comp_u.id = hc.completed_by
       WHERE hc.request_id = $1`,
      [id]
    );
    let ragMsgRes = await pool.query(
      `SELECT cm.*, 'Aegis Care Guide (RAG)' AS sender_name, 'assistant' AS sender_role
       FROM chat_messages cm
       WHERE cm.request_id = $1 AND cm.message_type = 'rag_suggestion'
       ORDER BY cm.created_at DESC
       LIMIT 1`,
      [id]
    );
    if (ragMsgRes.rows.length === 0 && !['resolved', 'cancelled'].includes(request.status)) {
      try {
        const generated = await postRagSuggestionToChat({
          pool,
          io: req.app.locals.io,
          requestId: request.id,
          authorUserId: request.requester_id,
          query: `${request.title} ${request.description || ''}`.trim(),
          category: request.category,
          urgency: request.urgency,
          preferFastImmediate: true,
        });
        ragMsgRes = { rows: [generated.message] };
      } catch (ragErr) {
        console.warn('[Aegis RAG] On-demand detail backfill failed:', ragErr.message);
      }
    }
    const iAmHelping = helpers.some(
      (h) => h.helper_id === req.user.id && ['coming', 'arrived'].includes(h.status)
    );

    return res.json({
      request: {
        ...request,
        helpers_count: helpers.filter((h) => ['coming', 'arrived'].includes(h.status)).length,
        i_am_helping: iAmHelping,
      },
      helpers,
      completion: completionRes.rows[0] || null,
      rag_suggestion: ragMsgRes.rows[0] || null,
    });
  } catch (err) {
    return next(err);
  }
});

/**
 * Helper clicks "I'm Coming to Help": joins the request & unlocks the shared chatbox.
 */
router.post('/:id/respond', requireAuth, async (req, res, next) => {
  try {
    const pool = req.app.locals.pool;
    const io = req.app.locals.io;
    const { id } = req.params;
    const {
      eta_minutes: etaMinutes = null,
      note = null,
      latitude,
      longitude,
    } = req.body || {};

    const reqRes = await pool.query('SELECT * FROM help_requests WHERE id = $1', [id]);
    if (reqRes.rows.length === 0) {
      return res.status(404).json({ error: 'Help request not found.' });
    }
    const helpRequest = reqRes.rows[0];
    if (['resolved', 'cancelled'].includes(helpRequest.status)) {
      return res.status(400).json({ error: 'This help request is already closed.' });
    }

    const lat = parseCoordinate(latitude);
    const lon = parseCoordinate(longitude);
    const hasCoords = isValidCoordinate(lat, lon);
    const parsedEta = etaMinutes !== null && etaMinutes !== undefined ? Number(etaMinutes) : null;

    const upsertRes = await pool.query(
      `INSERT INTO help_responses (
         request_id, helper_id, status, eta_minutes, helper_latitude, helper_longitude, note
       )
       VALUES ($1, $2, 'coming', $3, $4, $5, $6)
       ON CONFLICT (request_id, helper_id)
       DO UPDATE SET
         status = 'coming',
         eta_minutes = COALESCE(EXCLUDED.eta_minutes, help_responses.eta_minutes),
         helper_latitude = COALESCE(EXCLUDED.helper_latitude, help_responses.helper_latitude),
         helper_longitude = COALESCE(EXCLUDED.helper_longitude, help_responses.helper_longitude),
         note = COALESCE(EXCLUDED.note, help_responses.note),
         updated_at = NOW()
       RETURNING *`,
      [
        id,
        req.user.id,
        Number.isFinite(parsedEta) ? Math.max(1, Math.round(parsedEta)) : null,
        hasCoords ? lat : null,
        hasCoords ? lon : null,
        note ? String(note).trim() : null,
      ]
    );

    const responseRow = upsertRes.rows[0];

    if (helpRequest.status === 'open') {
      await pool.query(
        `UPDATE help_requests SET status = 'in_progress', updated_at = NOW() WHERE id = $1`,
        [id]
      );
    }

    const etaText = responseRow.eta_minutes ? ` (ETA ~${responseRow.eta_minutes} min)` : '';
    const sysMsgRes = await pool.query(
      `INSERT INTO chat_messages (request_id, sender_id, message_text, message_type)
       VALUES ($1, $2, $3, 'system')
       RETURNING *`,
      [id, req.user.id, `${req.user.fullName} is coming to help${etaText}.`]
    );

    if (io) {
      io.to(`request:${id}`).emit('chat_message', {
        ...sysMsgRes.rows[0],
        sender_name: req.user.fullName,
      });
    }

    await notifyHelperJoined({
      pool,
      io,
      request: helpRequest,
      helper: req.user,
      response: responseRow,
    });

    return res.status(201).json({
      response: responseRow,
      chat_room: `request:${id}`,
    });
  } catch (err) {
    return next(err);
  }
});

/**
 * Helper updates their arrival status (coming -> arrived -> completed / cancelled).
 */
router.patch('/:id/respond', requireAuth, async (req, res, next) => {
  try {
    const pool = req.app.locals.pool;
    const io = req.app.locals.io;
    const { id } = req.params;
    const { status } = req.body || {};

    if (!ALLOWED_RESPONSE_STATUSES.has(status)) {
      return res.status(400).json({ error: 'Invalid response status.' });
    }

    const updateRes = await pool.query(
      `UPDATE help_responses
       SET status = $1, updated_at = NOW()
       WHERE request_id = $2 AND helper_id = $3
       RETURNING *`,
      [status, id, req.user.id]
    );

    if (updateRes.rows.length === 0) {
      return res.status(404).json({ error: 'You have not joined this help request.' });
    }

    const sysMsgRes = await pool.query(
      `INSERT INTO chat_messages (request_id, sender_id, message_text, message_type)
       VALUES ($1, $2, $3, 'system')
       RETURNING *`,
      [id, req.user.id, `${req.user.fullName} updated status to: ${status}.`]
    );

    if (io) {
      io.to(`request:${id}`).emit('chat_message', {
        ...sysMsgRes.rows[0],
        sender_name: req.user.fullName,
      });
      io.to(`request:${id}`).emit('helper_status_updated', {
        request_id: id,
        helper_id: req.user.id,
        status,
      });
    }

    if (status === 'completed') {
      const reqRowRes = await pool.query('SELECT * FROM help_requests WHERE id = $1', [id]);
      if (reqRowRes.rows.length > 0) {
        await pool.query(
          `UPDATE help_requests SET status = 'resolved', updated_at = NOW() WHERE id = $1`,
          [id]
        );
        await saveHelpCompletionRecord({
          pool,
          helpRequest: reqRowRes.rows[0],
          completedByUserId: req.user.id,
          outcome: 'completed',
          resolutionNotes: req.body?.resolution_notes || null,
        });
      }
    }

    return res.json({ response: updateRes.rows[0] });
  } catch (err) {
    return next(err);
  }
});

/**
 * Mark a help request as helped / completed and save a permanent completion record.
 */
router.post('/:id/complete', requireAuth, async (req, res, next) => {
  try {
    const pool = req.app.locals.pool;
    const io = req.app.locals.io;
    const { id } = req.params;
    const { outcome = 'helped', resolution_notes: resolutionNotes = null } = req.body || {};

    const reqRes = await pool.query('SELECT * FROM help_requests WHERE id = $1', [id]);
    if (reqRes.rows.length === 0) {
      return res.status(404).json({ error: 'Help request not found.' });
    }
    const helpRequest = reqRes.rows[0];

    const helperCheck = await pool.query(
      `SELECT 1 FROM help_responses WHERE request_id = $1 AND helper_id = $2`,
      [id, req.user.id]
    );
    const isAllowed =
      helpRequest.requester_id === req.user.id ||
      helperCheck.rows.length > 0 ||
      req.user.role === 'ngo_coordinator';

    if (!isAllowed) {
      return res.status(403).json({
        error: 'Only the requester, a joined helper, or an NGO coordinator can mark help completed.',
      });
    }

    const updatedReq = await pool.query(
      `UPDATE help_requests SET status = 'resolved', updated_at = NOW() WHERE id = $1 RETURNING *`,
      [id]
    );
    await pool.query(
      `UPDATE help_responses SET status = 'completed', updated_at = NOW()
       WHERE request_id = $1 AND status IN ('coming', 'arrived')`,
      [id]
    );

    const completion = await saveHelpCompletionRecord({
      pool,
      helpRequest,
      completedByUserId: req.user.id,
      outcome,
      resolutionNotes,
    });

    const sysMsgRes = await pool.query(
      `INSERT INTO chat_messages (request_id, sender_id, message_text, message_type)
       VALUES ($1, $2, $3, 'system')
       RETURNING *`,
      [
        id,
        req.user.id,
        `${req.user.fullName} marked this help case as ${completion.outcome}. Record saved.`,
      ]
    );

    if (io) {
      io.to(`request:${id}`).emit('chat_message', {
        ...sysMsgRes.rows[0],
        sender_name: req.user.fullName,
      });
      io.to(`request:${id}`).emit('request_status_updated', {
        request_id: id,
        status: 'resolved',
        completion,
      });
    }

    return res.status(201).json({
      request: updatedReq.rows[0],
      completion,
    });
  } catch (err) {
    return next(err);
  }
});

/**
 * Requester updates overall help request status (e.g. resolved / cancelled).
 */
router.patch('/:id/status', requireAuth, async (req, res, next) => {
  try {
    const pool = req.app.locals.pool;
    const io = req.app.locals.io;
    const { id } = req.params;
    const { status, outcome = 'helped', resolution_notes: resolutionNotes = null } = req.body || {};

    if (!ALLOWED_REQUEST_STATUSES.has(status)) {
      return res.status(400).json({ error: 'Invalid request status.' });
    }

    const reqRes = await pool.query('SELECT * FROM help_requests WHERE id = $1', [id]);
    if (reqRes.rows.length === 0) {
      return res.status(404).json({ error: 'Help request not found.' });
    }
    if (reqRes.rows[0].requester_id !== req.user.id) {
      return res.status(403).json({ error: 'Only the requester can update this request status.' });
    }

    const updated = await pool.query(
      `UPDATE help_requests SET status = $1, updated_at = NOW() WHERE id = $2 RETURNING *`,
      [status, id]
    );

    let completion = null;
    if (status === 'resolved') {
      await pool.query(
        `UPDATE help_responses SET status = 'completed', updated_at = NOW()
         WHERE request_id = $1 AND status IN ('coming', 'arrived')`,
        [id]
      );
      completion = await saveHelpCompletionRecord({
        pool,
        helpRequest: reqRes.rows[0],
        completedByUserId: req.user.id,
        outcome,
        resolutionNotes,
      });
    }

    if (io) {
      io.to(`request:${id}`).emit('request_status_updated', {
        request_id: id,
        status,
        ...(completion ? { completion } : {}),
      });
    }

    return res.json({ request: updated.rows[0], ...(completion ? { completion } : {}) });
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
