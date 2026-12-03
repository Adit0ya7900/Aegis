const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const http = require('node:http');
const crypto = require('node:crypto');

const { haversineKm, isValidCoordinate } = require('../src/utils/geo');
const { createApp } = require('../src/app');

/**
 * Lightweight in-memory mock of PostgreSQL pool for testing backend logic
 * before a live PostgreSQL instance is connected.
 */
function createMockPool() {
  const users = [];
  const emailOtps = [];
  const helpRequests = [];
  const helpResponses = [];
  const helpCompletions = [];
  const chatMessages = [];
  const notifications = [];

  return {
    async query(sql, params = []) {
      const text = sql.replace(/\s+/g, ' ').trim();

      if (text === 'SELECT 1') {
        return { rows: [{ '?column?': 1 }] };
      }

      if (text.startsWith('SELECT id FROM users WHERE email = $1')) {
        const found = users.filter((u) => u.email === params[0]);
        return { rows: found.map((u) => ({ id: u.id })) };
      }

      if (text.startsWith('INSERT INTO email_otps')) {
        const otpRow = {
          id: crypto.randomUUID(),
          email: params[0],
          otp_code: params[1],
          expires_at: params[2] || new Date(Date.now() + 15 * 60 * 1000).toISOString(),
          verified_at: null,
          created_at: new Date().toISOString(),
        };
        emailOtps.push(otpRow);
        return { rows: [otpRow] };
      }

      if (text.includes('FROM email_otps')) {
        const isCooldownQuery = text.includes('retry_after_seconds');
        const rows = emailOtps
          .filter((o) => {
            if (o.email !== params[0]) return false;
            if (isCooldownQuery) {
              return Date.now() - new Date(o.created_at).getTime() < 60000;
            }
            return true;
          })
          .sort((a, b) => new Date(b.created_at) - new Date(a.created_at))
          .map((o) => ({
            ...o,
            retry_after_seconds: Math.max(
              0,
              Math.ceil((60000 - (Date.now() - new Date(o.created_at).getTime())) / 1000)
            ),
            is_expired: new Date(o.expires_at).getTime() < Date.now(),
          }));
        return { rows: rows.slice(0, 1) };
      }

      if (text.startsWith('UPDATE email_otps SET verified_at = NOW()')) {
        const row = emailOtps.find((o) => o.id === params[0]);
        if (row) row.verified_at = new Date().toISOString();
        return { rows: row ? [row] : [] };
      }

      if (text.startsWith('INSERT INTO users')) {
        const isSeedAdmin = text.includes("'ngo_coordinator'");
        const user = isSeedAdmin
          ? {
              id: crypto.randomUUID(),
              email: params[0],
              password_hash: params[1],
              full_name: params[2],
              phone: null,
              role: 'ngo_coordinator',
              is_email_verified: true,
              is_available_to_help: true,
              latitude: 28.6139,
              longitude: 77.209,
              last_location_at: new Date().toISOString(),
              created_at: new Date().toISOString(),
            }
          : {
              id: crypto.randomUUID(),
              email: params[0],
              password_hash: params[1],
              full_name: params[2],
              phone: params[3],
              role: params[4],
              is_email_verified: true,
              is_available_to_help: true,
              latitude: params[5],
              longitude: params[6],
              last_location_at: params[7],
              created_at: new Date().toISOString(),
            };
        users.push(user);
        return { rows: [user] };
      }

      if (text.startsWith('SELECT * FROM users WHERE email = $1')) {
        return { rows: users.filter((u) => u.email === params[0]) };
      }

      if (text.startsWith('SELECT * FROM users WHERE id = $1')) {
        return { rows: users.filter((u) => u.id === params[0]) };
      }

      if (text.startsWith('SELECT latitude, longitude FROM users WHERE id = $1')) {
        return { rows: users.filter((u) => u.id === params[0]) };
      }

      if (text.startsWith('UPDATE users SET latitude = $1, longitude = $2, last_location_at = NOW(), updated_at = NOW() WHERE id = $3')) {
        const u = users.find((x) => x.id === params[2]);
        if (u) {
          u.latitude = params[0];
          u.longitude = params[1];
        }
        return { rows: u ? [u] : [] };
      }

      if (text.startsWith('INSERT INTO help_requests')) {
        const reqRow = {
          id: crypto.randomUUID(),
          requester_id: params[0],
          title: params[1],
          description: params[2],
          category: params[3],
          urgency: params[4],
          status: 'open',
          latitude: params[5],
          longitude: params[6],
          location_label: params[7],
          radius_km: params[8],
          media_type: params[9],
          media_url: params[10],
          media_mime_type: params[11],
          created_at: new Date().toISOString(),
        };
        helpRequests.push(reqRow);
        return { rows: [reqRow] };
      }

      if (text.startsWith('INSERT INTO chat_messages')) {
        const inferredType =
          params[3] ||
          (text.includes("'rag_suggestion'")
            ? 'rag_suggestion'
            : text.includes("'system'")
            ? 'system'
            : 'text');
        const msg = {
          id: crypto.randomUUID(),
          request_id: params[0],
          sender_id: params[1],
          message_text: params[2],
          message_type: inferredType,
          created_at: new Date().toISOString(),
        };
        chatMessages.push(msg);
        return { rows: [msg] };
      }

      if (text.includes('FROM users WHERE id <> $3 AND is_available_to_help = TRUE')) {
        const [lat, lon, requesterId, radiusKm] = params;
        const nearby = users
          .filter((u) => u.id !== requesterId && u.is_available_to_help && u.latitude != null)
          .map((u) => ({
            ...u,
            distance_km: haversineKm(u.latitude, u.longitude, lat, lon),
          }))
          .filter((u) => u.distance_km <= radiusKm)
          .sort((a, b) => a.distance_km - b.distance_km);
        return { rows: nearby };
      }

      if (text.startsWith('INSERT INTO notifications')) {
        const notif = {
          id: crypto.randomUUID(),
          user_id: params[0],
          request_id: params[1],
          type: params[2] === 'helper_joined' ? 'helper_joined' : 'nearby_help_request',
          title: params[2] === 'helper_joined' ? params[3] : params[2],
          body: params[2] === 'helper_joined' ? params[4] : params[3],
          distance_km: params[4] ?? null,
          is_read: false,
          created_at: new Date().toISOString(),
        };
        notifications.push(notif);
        return { rows: [notif] };
      }

      if (text.includes('FROM help_requests hr JOIN users u ON u.id = hr.requester_id') && text.includes('haversine_km')) {
        const [lat, lon, radiusKm, currentUserId] = params;
        const rows = helpRequests
          .filter((hr) => ['open', 'in_progress'].includes(hr.status))
          .map((hr) => {
            const requester = users.find((u) => u.id === hr.requester_id);
            const dist = haversineKm(hr.latitude, hr.longitude, lat, lon);
            const helpersCount = helpResponses.filter(
              (r) => r.request_id === hr.id && ['coming', 'arrived'].includes(r.status)
            ).length;
            const iAmHelping = helpResponses.some(
              (r) => r.request_id === hr.id && r.helper_id === currentUserId && ['coming', 'arrived'].includes(r.status)
            );
            return {
              ...hr,
              requester_name: requester?.full_name || 'User',
              distance_km: dist,
              helpers_count: helpersCount,
              i_am_helping: iAmHelping,
            };
          })
          .filter((hr) => hr.distance_km <= Math.min(hr.radius_km, radiusKm));
        return { rows };
      }

      if (text.startsWith('SELECT * FROM help_requests WHERE id = $1')) {
        return { rows: helpRequests.filter((hr) => hr.id === params[0]) };
      }

      if (text.startsWith('INSERT INTO help_responses')) {
        let existing = helpResponses.find(
          (r) => r.request_id === params[0] && r.helper_id === params[1]
        );
        if (!existing) {
          existing = {
            id: crypto.randomUUID(),
            request_id: params[0],
            helper_id: params[1],
            status: 'coming',
            eta_minutes: params[2],
            helper_latitude: params[3],
            helper_longitude: params[4],
            note: params[5],
            created_at: new Date().toISOString(),
          };
          helpResponses.push(existing);
        }
        return { rows: [existing] };
      }

      if (text.startsWith("UPDATE help_requests SET status = 'in_progress'")) {
        const hr = helpRequests.find((x) => x.id === params[0]);
        if (hr) hr.status = 'in_progress';
        return { rows: hr ? [hr] : [] };
      }

      if (text.includes('SELECT DISTINCT user_id FROM')) {
        const reqObj = helpRequests.find((x) => x.id === params[0]);
        const set = new Set();
        if (reqObj) set.add(reqObj.requester_id);
        for (const r of helpResponses) {
          if (r.request_id === params[0] && ['coming', 'arrived'].includes(r.status)) {
            set.add(r.helper_id);
          }
        }
        set.delete(params[1]);
        return { rows: Array.from(set).map((user_id) => ({ user_id })) };
      }

      if (text.includes('AS is_requester') && text.includes('AS is_helper')) {
        const hr = helpRequests.find((x) => x.id === params[0]);
        if (!hr) return { rows: [] };
        const isRequester = hr.requester_id === params[1];
        const isHelper = helpResponses.some(
          (r) => r.request_id === params[0] && r.helper_id === params[1]
        );
        return { rows: [{ is_requester: isRequester, is_helper: isHelper }] };
      }

      if (text.includes('FROM chat_messages cm') && text.includes("AND cm.message_type = 'rag_suggestion'")) {
        const rows = chatMessages
          .filter((m) => m.request_id === params[0] && m.message_type === 'rag_suggestion')
          .map((m) => ({
            ...m,
            sender_name: 'Aegis Care Guide (RAG)',
            sender_role: 'assistant',
          }));
        return { rows: rows.slice(-1) };
      }

      if (text.includes('FROM chat_messages cm JOIN users u')) {
        const rows = chatMessages
          .filter((m) => m.request_id === params[0])
          .map((m) => {
            const sender = users.find((u) => u.id === m.sender_id);
            return {
              ...m,
              sender_name: sender?.full_name || 'User',
              sender_role: sender?.role || 'community_member',
            };
          });
        return { rows };
      }

      if (text.startsWith('SELECT title, description, category, urgency FROM help_requests WHERE id = $1')) {
        return { rows: helpRequests.filter((hr) => hr.id === params[0]) };
      }

      if (text.startsWith('SELECT 1 FROM help_responses WHERE request_id = $1 AND helper_id = $2')) {
        const found = helpResponses.some(
          (r) => r.request_id === params[0] && r.helper_id === params[1]
        );
        return { rows: found ? [{ '?column?': 1 }] : [] };
      }

      if (text.startsWith('SELECT helper_id FROM help_responses')) {
        return {
          rows: helpResponses
            .filter(
              (r) =>
                r.request_id === params[0] &&
                ['coming', 'arrived', 'completed'].includes(r.status)
            )
            .map((r) => ({ helper_id: r.helper_id })),
        };
      }

      if (text.startsWith("UPDATE help_requests SET status = 'resolved'")) {
        const hr = helpRequests.find((x) => x.id === params[0]);
        if (hr) hr.status = 'resolved';
        return { rows: hr ? [hr] : [] };
      }

      if (text.startsWith("UPDATE help_responses SET status = 'completed'")) {
        for (const r of helpResponses) {
          if (r.request_id === params[0] && ['coming', 'arrived'].includes(r.status)) {
            r.status = 'completed';
          }
        }
        return { rows: [] };
      }

      if (text.startsWith('INSERT INTO help_completions')) {
        let row = helpCompletions.find((c) => c.request_id === params[0]);
        if (!row) {
          row = {
            id: crypto.randomUUID(),
            request_id: params[0],
            requester_id: params[1],
            primary_helper_id: params[2],
            helper_ids: params[3],
            helpers_count: params[4],
            outcome: params[5],
            resolution_notes: params[6],
            response_time_minutes: params[7],
            completed_by: params[8],
            completed_at: new Date().toISOString(),
          };
          helpCompletions.push(row);
        }
        return { rows: [row] };
      }

      if (text.includes('FROM help_completions hc JOIN help_requests hr')) {
        const filterUserId = params[0] || null;
        const rows = helpCompletions
          .filter((hc) => {
            if (!filterUserId) return true;
            return (
              hc.requester_id === filterUserId ||
              hc.completed_by === filterUserId ||
              (Array.isArray(hc.helper_ids) && hc.helper_ids.includes(filterUserId))
            );
          })
          .map((hc) => {
            const hr = helpRequests.find((x) => x.id === hc.request_id);
            const reqU = users.find((u) => u.id === hc.requester_id);
            const helpU = users.find((u) => u.id === hc.primary_helper_id);
            const compU = users.find((u) => u.id === hc.completed_by);
            return {
              ...hc,
              title: hr?.title,
              category: hr?.category,
              urgency: hr?.urgency,
              requester_name: reqU?.full_name,
              primary_helper_name: helpU?.full_name || null,
              completed_by_name: compU?.full_name,
            };
          });
        return { rows };
      }

      if (text.includes('FROM notifications n')) {
        const rows = notifications
          .filter((n) => n.user_id === params[0])
          .map((n) => ({ ...n }));
        return { rows };
      }

      return { rows: [] };
    },
  };
}

function requestJson(baseUrl, path, { method = 'GET', token, body } = {}) {
  return new Promise((resolve, reject) => {
    const url = new URL(path, baseUrl);
    const payload = body ? JSON.stringify(body) : null;
    const req = http.request(
      url,
      {
        method,
        headers: {
          ...(payload ? { 'Content-Type': 'application/json' } : {}),
          ...(token ? { Authorization: `Bearer ${token}` } : {}),
        },
      },
      (res) => {
        let data = '';
        res.on('data', (chunk) => {
          data += chunk;
        });
        res.on('end', () => {
          resolve({ status: res.statusCode, body: JSON.parse(data) });
        });
      }
    );
    req.on('error', reject);
    if (payload) req.write(payload);
    req.end();
  });
}

test('Haversine distance validates 5 km radius accurately', () => {
  assert.equal(isValidCoordinate(28.6139, 77.209), true);
  assert.equal(isValidCoordinate(91, 0), false);

  // ~2.2 km apart
  const near = haversineKm(28.6139, 77.209, 28.63, 77.22);
  assert.ok(near > 1.5 && near < 3.0);

  // ~14 km apart
  const far = haversineKm(28.6139, 77.209, 28.72, 77.29);
  assert.ok(far > 5.0);
});

test('Full Aegis flow: email registration, 5km help alert, audio upload, helper join & chatbox', async () => {
  const pool = createMockPool();
  const emitted = [];
  const io = {
    to(room) {
      return {
        emit(event, payload) {
          emitted.push({ room, event, payload });
        },
      };
    },
  };

  const app = createApp({ pool, io });
  const server = app.listen(0);
  const baseUrl = `http://127.0.0.1:${server.address().port}`;
  let uploadedRelPath = null;

  try {
    async function registerWithOtp(body) {
      const otpRes = await requestJson(baseUrl, '/api/auth/send-otp', {
        method: 'POST',
        body: { email: body.email },
      });
      assert.equal(otpRes.status, 200);
      assert.equal(otpRes.body.resend_cooldown_seconds, 60);
      assert.ok(otpRes.body.dev_otp);

      // Immediate resend within 60 seconds must be rate-limited (429)
      const resendBlocked = await requestJson(baseUrl, '/api/auth/send-otp', {
        method: 'POST',
        body: { email: body.email },
      });
      assert.equal(resendBlocked.status, 429);
      assert.ok(
        resendBlocked.body.retry_after_seconds >= 1 &&
          resendBlocked.body.retry_after_seconds <= 60
      );

      // Verify OTP explicitly first (2-step flow) before register
      const verifyRes = await requestJson(baseUrl, '/api/auth/verify-otp', {
        method: 'POST',
        body: { email: body.email, otp: otpRes.body.dev_otp },
      });
      assert.equal(verifyRes.status, 200);
      assert.equal(verifyRes.body.verified, true);

      return requestJson(baseUrl, '/api/auth/register', {
        method: 'POST',
        body: { ...body, otp: otpRes.body.dev_otp },
      });
    }

    // 0. Registration without OTP is rejected
    const unverifiedReg = await requestJson(baseUrl, '/api/auth/register', {
      method: 'POST',
      body: {
        email: 'asha@village.org',
        password: 'password123',
        full_name: 'Asha Devi',
      },
    });
    assert.equal(unverifiedReg.status, 400);

    // 1. Register requester (remote area) via Email OTP
    const regReq = await registerWithOtp({
      email: 'asha@village.org',
      password: 'password123',
      full_name: 'Asha Devi',
      latitude: 28.6139,
      longitude: 77.209,
    });
    assert.equal(regReq.status, 201);
    assert.equal(regReq.body.user.is_email_verified, true);
    const requesterToken = regReq.body.token;

    // 2. Register nearby helper (~2 km away -> inside 5km)
    const regNearHelper = await registerWithOtp({
      email: 'rahul@ngo.org',
      password: 'password123',
      full_name: 'Rahul Volunteer',
      role: 'volunteer',
      latitude: 28.625,
      longitude: 77.215,
    });
    assert.equal(regNearHelper.status, 201);
    const helperToken = regNearHelper.body.token;

    // 3. Register distant user (~20 km away -> outside 5km)
    const regFarUser = await registerWithOtp({
      email: 'far@city.org',
      password: 'password123',
      full_name: 'Far User',
      latitude: 28.79,
      longitude: 77.32,
    });
    assert.equal(regFarUser.status, 201);
    const farToken = regFarUser.body.token;

    // 4. Create help request with audio help message using multipart form-data
    const form = new FormData();
    form.append('title', 'Need urgent insulin and medical kit');
    form.append('description', 'Road flooded, clinic unreachable');
    form.append('category', 'health');
    form.append('urgency', 'critical');
    form.append('latitude', '28.6139');
    form.append('longitude', '77.209');
    form.append('media', new Blob(['fake-audio-bytes'], { type: 'audio/mp4' }), 'help.m4a');

    const createRes = await fetch(`${baseUrl}/api/requests`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${requesterToken}` },
      body: form,
    });
    const createdJson = await createRes.json();
    assert.equal(createRes.status, 201);
    assert.equal(createdJson.request.media_type, 'audio');
    assert.ok(createdJson.request.media_url.startsWith('/uploads/audio/'));
    uploadedRelPath = createdJson.request.media_url;
    assert.equal(createdJson.notified_nearby_count, 1);

    // Verify Socket.IO nearby alert was emitted only to the nearby helper
    const nearbyEmits = emitted.filter((e) => e.event === 'nearby_help_alert');
    assert.equal(nearbyEmits.length, 1);
    assert.equal(nearbyEmits[0].room, `user:${regNearHelper.body.user.id}`);

    // Verify nearby feed sees it for helper, not for far user
    const nearbyForHelper = await requestJson(baseUrl, '/api/requests/nearby?lat=28.625&lon=77.215', {
      token: helperToken,
    });
    assert.equal(nearbyForHelper.body.requests.length, 1);

    const nearbyForFar = await requestJson(baseUrl, '/api/requests/nearby?lat=28.79&lon=77.32', {
      token: farToken,
    });
    assert.equal(nearbyForFar.body.requests.length, 0);

    const requestId = createdJson.request.id;

    // 5. Before joining, helper cannot access chatbox
    const blockedChat = await requestJson(baseUrl, `/api/chat/${requestId}/messages`, {
      token: helperToken,
    });
    assert.equal(blockedChat.status, 403);

    // 6. Helper taps "I'm Coming to Help"
    const joinRes = await requestJson(baseUrl, `/api/requests/${requestId}/respond`, {
      method: 'POST',
      token: helperToken,
      body: { eta_minutes: 15, note: 'Bringing first aid & insulin' },
    });
    assert.equal(joinRes.status, 201);

    // 7. Helper & Requester can now talk in the coordination chatbox
    const sendHelperMsg = await requestJson(baseUrl, `/api/chat/${requestId}/messages`, {
      method: 'POST',
      token: helperToken,
      body: { message_text: 'On my bike, reaching your landmark in 15 mins!' },
    });
    assert.equal(sendHelperMsg.status, 201);

    const chatHistory = await requestJson(baseUrl, `/api/chat/${requestId}/messages`, {
      token: requesterToken,
    });
    assert.equal(chatHistory.status, 200);
    assert.ok(chatHistory.body.messages.some((m) => m.message_text.includes('reaching your landmark')));
    // Verify RAG pipeline posted an interim guidance suggestion on request creation
    assert.ok(chatHistory.body.messages.some((m) => m.message_type === 'rag_suggestion'));

    // 7b. Ask RAG assistant on-demand in chatbox
    const ragRes = await requestJson(baseUrl, `/api/chat/${requestId}/rag-suggest`, {
      method: 'POST',
      token: requesterToken,
      body: { question: 'What should we do for low blood sugar while waiting?' },
    });
    assert.equal(ragRes.status, 201);
    assert.equal(ragRes.body.message.message_type, 'rag_suggestion');
    assert.ok(ragRes.body.sources.length >= 1);

    // 7c. Mark help completed & verify permanent completion record is saved
    const completeRes = await requestJson(baseUrl, `/api/requests/${requestId}/complete`, {
      method: 'POST',
      token: requesterToken,
      body: {
        outcome: 'helped',
        resolution_notes: 'Volunteer Rahul delivered insulin and first aid safely.',
      },
    });
    assert.equal(completeRes.status, 201);
    assert.equal(completeRes.body.completion.outcome, 'helped');
    assert.equal(completeRes.body.completion.helpers_count, 1);

    const recordsRes = await requestJson(baseUrl, '/api/requests/records/completed', {
      token: requesterToken,
    });
    assert.equal(recordsRes.status, 200);
    assert.equal(recordsRes.body.records.length, 1);
    assert.equal(recordsRes.body.records[0].title, 'Need urgent insulin and medical kit');

    // Unrelated user does NOT see someone else's completed case record
    const farRecordsRes = await requestJson(baseUrl, '/api/requests/records/completed', {
      token: farToken,
    });
    assert.equal(farRecordsRes.status, 200);
    assert.equal(farRecordsRes.body.records.length, 0);

    // 8. Default admin/admin login works without prior registration
    const adminLogin = await requestJson(baseUrl, '/api/auth/login', {
      method: 'POST',
      body: { email: 'admin', password: 'admin' },
    });
    assert.equal(adminLogin.status, 200);
    assert.equal(adminLogin.body.user.email, 'admin');
    assert.ok(adminLogin.body.token);
  } finally {
    server.close();
    if (uploadedRelPath) {
      const fullPath = path.resolve(__dirname, '..', uploadedRelPath.replace(/^\//, ''));
      if (fs.existsSync(fullPath)) fs.unlinkSync(fullPath);
    }
  }
});
