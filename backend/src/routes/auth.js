const express = require('express');
const bcrypt = require('bcryptjs');
const { signToken, requireAuth } = require('../middleware/auth');
const { isValidCoordinate, parseCoordinate } = require('../utils/geo');
const { ensureDefaultAdmin } = require('../services/seedAdmin');
const { hasSmtpConfig, createAndSendOtp, verifyEmailOtp } = require('../services/otpService');

const router = express.Router();

const EMAIL_REGEX = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const ALLOWED_ROLES = new Set(['community_member', 'volunteer', 'ngo_coordinator']);

function sanitizeUser(user) {
  if (!user) return null;
  return {
    id: user.id,
    email: user.email,
    full_name: user.full_name,
    phone: user.phone,
    role: user.role,
    is_email_verified: Boolean(user.is_email_verified),
    is_available_to_help: user.is_available_to_help,
    latitude: user.latitude,
    longitude: user.longitude,
    last_location_at: user.last_location_at,
    created_at: user.created_at,
  };
}

router.get('/smtp-status', (req, res) => {
  res.json({ smtp_configured: hasSmtpConfig() });
});

router.post('/send-otp', async (req, res, next) => {
  try {
    const pool = req.app.locals.pool;
    const { email } = req.body || {};
    const normalizedEmail = typeof email === 'string' ? email.trim().toLowerCase() : '';

    if (!EMAIL_REGEX.test(normalizedEmail)) {
      return res.status(400).json({ error: 'Please provide a valid email ID.' });
    }

    const existing = await pool.query('SELECT id FROM users WHERE email = $1', [normalizedEmail]);
    if (existing.rows.length > 0) {
      return res.status(409).json({ error: 'An account with this email ID already exists.' });
    }

    const result = await createAndSendOtp(pool, normalizedEmail);
    if (result.rateLimited) {
      return res.status(429).json({
        error: `Please wait ${result.retryAfterSeconds}s before requesting another OTP.`,
        retry_after_seconds: result.retryAfterSeconds,
      });
    }

    return res.json({
      message:
        result.deliveredVia === 'smtp'
          ? 'Verification OTP emailed to your inbox.'
          : result.deliveredVia === 'ethereal_smtp'
          ? 'OTP sent via test SMTP server.'
          : 'OTP generated for registration.',
      expires_at: result.expiresAt,
      resend_cooldown_seconds: result.resendCooldownSeconds,
      delivered_via: result.deliveredVia,
      ...(result.previewUrl ? { preview_url: result.previewUrl } : {}),
      ...(result.devOtp ? { dev_otp: result.devOtp } : {}),
    });
  } catch (err) {
    return next(err);
  }
});

router.post('/verify-otp', async (req, res, next) => {
  try {
    const pool = req.app.locals.pool;
    const { email, otp } = req.body || {};
    const normalizedEmail = typeof email === 'string' ? email.trim().toLowerCase() : '';

    if (!EMAIL_REGEX.test(normalizedEmail)) {
      return res.status(400).json({ error: 'Please provide a valid email ID.' });
    }

    const check = await verifyEmailOtp(pool, normalizedEmail, otp, {
      allowAlreadyVerified: true,
    });
    if (!check.valid) {
      return res.status(400).json({ error: check.reason });
    }

    return res.json({ verified: true, message: 'Email OTP verified successfully.' });
  } catch (err) {
    return next(err);
  }
});

router.post('/register', async (req, res, next) => {
  try {
    const pool = req.app.locals.pool;
    const {
      email,
      password,
      full_name: fullName,
      phone = null,
      role = 'community_member',
      otp,
      latitude,
      longitude,
    } = req.body || {};

    const normalizedEmail = typeof email === 'string' ? email.trim().toLowerCase() : '';
    const trimmedName = typeof fullName === 'string' ? fullName.trim() : '';

    if (!EMAIL_REGEX.test(normalizedEmail)) {
      return res.status(400).json({ error: 'Please provide a valid email ID.' });
    }
    if (typeof password !== 'string' || password.length < 6) {
      return res.status(400).json({ error: 'Password must be at least 6 characters.' });
    }
    if (trimmedName.length < 2) {
      return res.status(400).json({ error: 'Full name is required.' });
    }

    const chosenRole = ALLOWED_ROLES.has(role) ? role : 'community_member';
    const lat = parseCoordinate(latitude);
    const lon = parseCoordinate(longitude);
    const hasCoords = isValidCoordinate(lat, lon);

    const existing = await pool.query('SELECT id FROM users WHERE email = $1', [normalizedEmail]);
    if (existing.rows.length > 0) {
      return res.status(409).json({ error: 'An account with this email ID already exists.' });
    }

    const otpCheck = await verifyEmailOtp(pool, normalizedEmail, otp);
    if (!otpCheck.valid) {
      return res.status(400).json({ error: otpCheck.reason });
    }

    const passwordHash = await bcrypt.hash(password, 10);
    const insertRes = await pool.query(
      `INSERT INTO users (email, password_hash, full_name, phone, role, is_email_verified, latitude, longitude, last_location_at)
       VALUES ($1, $2, $3, $4, $5, TRUE, $6, $7, $8)
       RETURNING *`,
      [
        normalizedEmail,
        passwordHash,
        trimmedName,
        phone ? String(phone).trim() : null,
        chosenRole,
        hasCoords ? lat : null,
        hasCoords ? lon : null,
        hasCoords ? new Date().toISOString() : null,
      ]
    );

    const user = insertRes.rows[0];
    const token = signToken(user);

    return res.status(201).json({
      token,
      user: sanitizeUser(user),
    });
  } catch (err) {
    return next(err);
  }
});

router.post('/login', async (req, res, next) => {
  try {
    const pool = req.app.locals.pool;
    const { email, password } = req.body || {};
    const normalizedEmail = typeof email === 'string' ? email.trim().toLowerCase() : '';

    if (!normalizedEmail || typeof password !== 'string') {
      return res.status(400).json({ error: 'Email ID and password are required.' });
    }

    if (normalizedEmail === 'admin') {
      await ensureDefaultAdmin(pool);
    }

    const result = await pool.query('SELECT * FROM users WHERE email = $1', [normalizedEmail]);
    if (result.rows.length === 0) {
      return res.status(401).json({ error: 'Invalid email ID or password.' });
    }

    const user = result.rows[0];
    const valid = await bcrypt.compare(password, user.password_hash);
    if (!valid) {
      return res.status(401).json({ error: 'Invalid email ID or password.' });
    }

    const token = signToken(user);
    return res.json({
      token,
      user: sanitizeUser(user),
    });
  } catch (err) {
    return next(err);
  }
});

router.get('/me', requireAuth, async (req, res, next) => {
  try {
    const pool = req.app.locals.pool;
    const result = await pool.query('SELECT * FROM users WHERE id = $1', [req.user.id]);
    if (result.rows.length === 0) {
      return res.status(404).json({ error: 'User not found.' });
    }
    return res.json({ user: sanitizeUser(result.rows[0]) });
  } catch (err) {
    return next(err);
  }
});

router.patch('/location', requireAuth, async (req, res, next) => {
  try {
    const pool = req.app.locals.pool;
    const { latitude, longitude, is_available_to_help: isAvailable, fcm_token: fcmToken } =
      req.body || {};

    const lat = parseCoordinate(latitude);
    const lon = parseCoordinate(longitude);
    if (!isValidCoordinate(lat, lon)) {
      return res.status(400).json({ error: 'Valid GPS latitude and longitude are required.' });
    }

    const result = await pool.query(
      `UPDATE users
       SET latitude = $1,
           longitude = $2,
           last_location_at = NOW(),
           is_available_to_help = COALESCE($3, is_available_to_help),
           fcm_token = COALESCE($4, fcm_token),
           updated_at = NOW()
       WHERE id = $5
       RETURNING *`,
      [
        lat,
        lon,
        typeof isAvailable === 'boolean' ? isAvailable : null,
        typeof fcmToken === 'string' ? fcmToken : null,
        req.user.id,
      ]
    );

    if (result.rows.length === 0) {
      return res.status(404).json({ error: 'User not found.' });
    }

    return res.json({ user: sanitizeUser(result.rows[0]) });
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
