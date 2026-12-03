const { Server } = require('socket.io');
const { verifyToken } = require('../middleware/auth');
const { ensureChatParticipant } = require('../routes/chat');
const { isValidCoordinate, parseCoordinate } = require('../utils/geo');

function attachSocketServer(httpServer, { pool, corsOrigin = '*' }) {
  const io = new Server(httpServer, {
    cors: {
      origin: corsOrigin,
      methods: ['GET', 'POST', 'PATCH'],
    },
  });

  io.use((socket, next) => {
    try {
      const token =
        socket.handshake.auth?.token ||
        (socket.handshake.headers?.authorization || '').replace(/^Bearer\s+/i, '');
      if (!token) {
        return next(new Error('Authentication token required'));
      }
      const payload = verifyToken(token);
      socket.user = {
        id: payload.sub,
        email: payload.email,
        fullName: payload.fullName,
        role: payload.role,
      };
      return next();
    } catch (err) {
      return next(new Error('Invalid authentication token'));
    }
  });

  io.on('connection', (socket) => {
    const userRoom = `user:${socket.user.id}`;
    socket.join(userRoom);

    socket.on('update_location', async ({ latitude, longitude } = {}, ack) => {
      try {
        const lat = parseCoordinate(latitude);
        const lon = parseCoordinate(longitude);
        if (!isValidCoordinate(lat, lon)) {
          if (ack) ack({ ok: false, error: 'Invalid GPS coordinates' });
          return;
        }
        await pool.query(
          `UPDATE users
           SET latitude = $1, longitude = $2, last_location_at = NOW(), updated_at = NOW()
           WHERE id = $3`,
          [lat, lon, socket.user.id]
        );
        if (ack) ack({ ok: true });
      } catch (err) {
        if (ack) ack({ ok: false, error: err.message });
      }
    });

    socket.on('join_request_chat', async ({ request_id: requestId } = {}, ack) => {
      try {
        if (!requestId) {
          if (ack) ack({ ok: false, error: 'request_id is required' });
          return;
        }
        const access = await ensureChatParticipant(pool, requestId, socket.user.id);
        if (!access.exists || !access.allowed) {
          if (ack) ack({ ok: false, error: 'Not authorized for this chat room' });
          return;
        }
        socket.join(`request:${requestId}`);
        if (ack) ack({ ok: true, room: `request:${requestId}` });
      } catch (err) {
        if (ack) ack({ ok: false, error: err.message });
      }
    });

    socket.on('leave_request_chat', ({ request_id: requestId } = {}) => {
      if (requestId) {
        socket.leave(`request:${requestId}`);
      }
    });

    socket.on('send_chat_message', async ({ request_id: requestId, message_text: messageText } = {}, ack) => {
      try {
        const trimmed = typeof messageText === 'string' ? messageText.trim() : '';
        if (!requestId || !trimmed) {
          if (ack) ack({ ok: false, error: 'request_id and message_text are required' });
          return;
        }
        const access = await ensureChatParticipant(pool, requestId, socket.user.id);
        if (!access.exists || !access.allowed) {
          if (ack) ack({ ok: false, error: 'Join as a helper first to chat' });
          return;
        }

        const insertRes = await pool.query(
          `INSERT INTO chat_messages (request_id, sender_id, message_text, message_type)
           VALUES ($1, $2, $3, 'text')
           RETURNING *`,
          [requestId, socket.user.id, trimmed]
        );

        const fullMessage = {
          ...insertRes.rows[0],
          sender_name: socket.user.fullName,
          sender_role: socket.user.role,
        };

        io.to(`request:${requestId}`).emit('chat_message', fullMessage);
        if (ack) ack({ ok: true, message: fullMessage });
      } catch (err) {
        if (ack) ack({ ok: false, error: err.message });
      }
    });
  });

  return io;
}

module.exports = {
  attachSocketServer,
};
