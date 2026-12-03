/**
 * Finds nearby users within radiusKm using PostgreSQL haversine_km,
 * creates notification rows, and emits real-time Socket.IO alerts.
 */
async function notifyNearbyUsers({ pool, io, request, requesterName }) {
  const radiusKm = Number(request.radius_km || 5.0);

  const nearbyQuery = `
    SELECT id, full_name, email, fcm_token,
           haversine_km(latitude, longitude, $1, $2) AS distance_km
    FROM users
    WHERE id <> $3
      AND is_available_to_help = TRUE
      AND latitude IS NOT NULL
      AND longitude IS NOT NULL
      AND haversine_km(latitude, longitude, $1, $2) <= $4
    ORDER BY distance_km ASC
  `;

  const { rows: nearbyUsers } = await pool.query(nearbyQuery, [
    request.latitude,
    request.longitude,
    request.requester_id,
    radiusKm,
  ]);

  const title = `Help needed (${request.urgency.toUpperCase()}): ${request.title}`;
  const mediaHint =
    request.media_type === 'video'
      ? ' Includes a video help message.'
      : request.media_type === 'audio'
      ? ' Includes an audio help message.'
      : '';

  const createdNotifications = [];

  for (const nearby of nearbyUsers) {
    const distanceKm = Number(Number(nearby.distance_km).toFixed(2));
    const body = `${requesterName} needs ${request.category} help ~${distanceKm} km away.${mediaHint}`;

    const insertRes = await pool.query(
      `INSERT INTO notifications (user_id, request_id, type, title, body, distance_km)
       VALUES ($1, $2, 'nearby_help_request', $3, $4, $5)
       RETURNING *`,
      [nearby.id, request.id, title, body, distanceKm]
    );

    const notification = insertRes.rows[0];
    createdNotifications.push(notification);

    if (io) {
      io.to(`user:${nearby.id}`).emit('nearby_help_alert', {
        notification,
        request: {
          ...request,
          requester_name: requesterName,
          distance_km: distanceKm,
        },
      });
    }
  }

  return {
    notifiedCount: nearbyUsers.length,
    notifications: createdNotifications,
  };
}

/**
 * Notifies the requester and active helpers when a new helper joins to help.
 */
async function notifyHelperJoined({ pool, io, request, helper, response }) {
  const participantsRes = await pool.query(
    `SELECT DISTINCT user_id FROM (
       SELECT requester_id AS user_id FROM help_requests WHERE id = $1
       UNION
       SELECT helper_id AS user_id FROM help_responses
       WHERE request_id = $1 AND status IN ('coming', 'arrived')
     ) p
     WHERE user_id <> $2`,
    [request.id, helper.id]
  );

  const title = `${helper.fullName} is coming to help`;
  const etaNote = response.eta_minutes ? ` (ETA ~${response.eta_minutes} min)` : '';
  const body = `${helper.fullName} joined "${request.title}"${etaNote}. Open the chatbox to coordinate.`;

  for (const row of participantsRes.rows) {
    const insertRes = await pool.query(
      `INSERT INTO notifications (user_id, request_id, type, title, body)
       VALUES ($1, $2, 'helper_joined', $3, $4)
       RETURNING *`,
      [row.user_id, request.id, title, body]
    );

    if (io) {
      io.to(`user:${row.user_id}`).emit('helper_joined_alert', {
        notification: insertRes.rows[0],
        request_id: request.id,
        helper: {
          id: helper.id,
          full_name: helper.fullName,
          status: response.status,
          eta_minutes: response.eta_minutes,
        },
      });
    }
  }
}

module.exports = {
  notifyNearbyUsers,
  notifyHelperJoined,
};
