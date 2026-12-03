const crypto = require('crypto');
const nodemailer = require('nodemailer');
const env = require('../config/env');

let cachedEtherealTransporter = null;

function generateOtpCode() {
  return String(crypto.randomInt(100000, 1000000));
}

function hasSmtpConfig() {
  return Boolean((env.smtpHost || env.smtpService) && env.smtpUser && env.smtpPass);
}

async function getTransporter() {
  if (env.nodeEnv === 'test') {
    return { transporter: null, mode: 'dev_console' };
  }

  if (hasSmtpConfig()) {
    const config = env.smtpHost
      ? {
          host: env.smtpHost,
          port: env.smtpPort,
          secure: env.smtpSecure,
          auth: { user: env.smtpUser, pass: env.smtpPass },
          connectionTimeout: 8000,
          greetingTimeout: 8000,
          socketTimeout: 10000,
        }
      : {
          service: env.smtpService,
          auth: { user: env.smtpUser, pass: env.smtpPass },
          connectionTimeout: 8000,
          greetingTimeout: 8000,
          socketTimeout: 10000,
        };
    return { transporter: nodemailer.createTransport(config), mode: 'smtp' };
  }

  if (env.smtpUseEthereal && env.nodeEnv !== 'production' && env.nodeEnv !== 'test') {
    try {
      if (!cachedEtherealTransporter) {
        const testAcc = await Promise.race([
          nodemailer.createTestAccount(),
          new Promise((_, reject) =>
            setTimeout(() => reject(new Error('Ethereal timeout')), 3000)
          ),
        ]);
        cachedEtherealTransporter = nodemailer.createTransport({
          host: testAcc.smtp.host,
          port: testAcc.smtp.port,
          secure: testAcc.smtp.secure,
          auth: { user: testAcc.user, pass: testAcc.pass },
          connectionTimeout: 5000,
          greetingTimeout: 5000,
          socketTimeout: 8000,
        });
      }
      return { transporter: cachedEtherealTransporter, mode: 'ethereal_smtp' };
    } catch (err) {
      console.warn('[Aegis SMTP] Ethereal fallback unavailable:', err.message);
    }
  }

  return { transporter: null, mode: 'dev_console' };
}

async function sendOtpEmail(email, otpCode) {
  const { transporter, mode } = await getTransporter();
  if (!transporter) {
    console.log(`[Aegis OTP] Email=${email} Code=${otpCode} (valid 15 min)`);
    return { deliveredVia: 'dev_console', previewUrl: null };
  }

  const fromAddress = env.smtpFrom || `Aegis <${env.smtpUser || 'no-reply@aegis.org'}>`;

  try {
    const info = await transporter.sendMail({
      from: fromAddress,
      to: email,
      subject: 'Aegis — Your Email Verification OTP',
      text: `Your Aegis registration verification code is ${otpCode}. It expires in 15 minutes.`,
      html: `<div style="font-family:sans-serif;max-width:460px;padding:20px;border:1px solid #dce5e8;border-radius:12px;">
               <h2 style="color:#0B4F56;margin-top:0;">Aegis Verification Code</h2>
               <p>Use this 6-digit OTP to verify your email ID and complete registration:</p>
               <div style="font-size:28px;font-weight:800;letter-spacing:6px;color:#0E2428;padding:12px 16px;background:#E5F3F2;border-radius:8px;display:inline-block;">${otpCode}</div>
               <p style="color:#536C70;font-size:13px;margin-top:16px;">This code expires in 15 minutes.</p>
             </div>`,
    });

    const previewUrl =
      mode === 'ethereal_smtp' ? nodemailer.getTestMessageUrl(info) || null : null;
    if (previewUrl) {
      console.log(`[Aegis SMTP Preview] ${email} -> ${previewUrl}`);
    }

    return {
      deliveredVia: mode,
      previewUrl,
    };
  } catch (err) {
    if (mode === 'ethereal_smtp') {
      cachedEtherealTransporter = null;
      console.warn('[Aegis SMTP] Ethereal send failed, using dev console:', err.message);
      console.log(`[Aegis OTP] Email=${email} Code=${otpCode} (valid 15 min)`);
      return { deliveredVia: 'dev_console', previewUrl: null };
    }
    throw new Error(`SMTP email delivery failed: ${err.message}`);
  }
}

const OTP_RESEND_COOLDOWN_SECONDS = 60;

async function getResendCooldownSeconds(pool, email) {
  const res = await pool.query(
    `SELECT created_at,
            GREATEST(0, CEIL(${OTP_RESEND_COOLDOWN_SECONDS} - EXTRACT(EPOCH FROM (NOW() - created_at))))::int AS retry_after_seconds
     FROM email_otps
     WHERE email = $1
       AND created_at > NOW() - INTERVAL '60 seconds'
     ORDER BY created_at DESC
     LIMIT 1`,
    [email]
  );

  if (res.rows.length === 0) return 0;

  const row = res.rows[0];
  if (typeof row.retry_after_seconds === 'number') {
    return Math.max(0, row.retry_after_seconds);
  }
  const elapsedMs = Date.now() - new Date(row.created_at).getTime();
  return Math.max(0, Math.ceil((OTP_RESEND_COOLDOWN_SECONDS * 1000 - elapsedMs) / 1000));
}

async function createAndSendOtp(pool, email) {
  const retryAfterSeconds = await getResendCooldownSeconds(pool, email);
  if (retryAfterSeconds > 0) {
    return {
      rateLimited: true,
      retryAfterSeconds,
    };
  }

  const otpCode = generateOtpCode();
  const fallbackExpiresAt = new Date(Date.now() + 15 * 60 * 1000).toISOString();

  // Compute expires_at inside PostgreSQL using NOW() so DB and comparison share the same clock.
  const insertRes = await pool.query(
    `INSERT INTO email_otps (email, otp_code, expires_at)
     VALUES ($1, $2, NOW() + INTERVAL '15 minutes')
     RETURNING expires_at`,
    [email, otpCode]
  );

  const expiresAt = insertRes.rows[0]?.expires_at || fallbackExpiresAt;
  const delivery = await sendOtpEmail(email, otpCode);
  return {
    rateLimited: false,
    resendCooldownSeconds: OTP_RESEND_COOLDOWN_SECONDS,
    expiresAt,
    deliveredVia: delivery.deliveredVia,
    previewUrl: delivery.previewUrl,
    devOtp: delivery.deliveredVia !== 'smtp' && env.nodeEnv !== 'production' ? otpCode : undefined,
  };
}

/**
 * Verifies an OTP for `email`.
 * Uses PostgreSQL's NOW() clock via `is_expired` to avoid local vs database clock skew.
 */
async function verifyEmailOtp(pool, email, otpCode, { allowAlreadyVerified = true } = {}) {
  const trimmedOtp = typeof otpCode === 'string' ? otpCode.trim() : '';
  if (!trimmedOtp) {
    return { valid: false, reason: 'OTP verification code is required.' };
  }

  const res = await pool.query(
    `SELECT *, (expires_at < NOW()) AS is_expired
     FROM email_otps
     WHERE email = $1
     ORDER BY created_at DESC
     LIMIT 1`,
    [email]
  );

  if (res.rows.length === 0) {
    return { valid: false, reason: 'No active OTP found. Please request a new OTP.' };
  }

  const row = res.rows[0];
  const isExpired =
    typeof row.is_expired === 'boolean'
      ? row.is_expired
      : new Date(row.expires_at).getTime() < Date.now();

  if (isExpired) {
    return { valid: false, reason: 'OTP has expired. Please request a new OTP.' };
  }

  if (row.otp_code !== trimmedOtp) {
    return { valid: false, reason: 'Invalid OTP code.' };
  }

  if (row.verified_at && !allowAlreadyVerified) {
    return { valid: false, reason: 'This OTP was already used. Please request a new one.' };
  }

  if (!row.verified_at) {
    await pool.query(`UPDATE email_otps SET verified_at = NOW() WHERE id = $1`, [row.id]);
  }

  return { valid: true };
}

module.exports = {
  OTP_RESEND_COOLDOWN_SECONDS,
  hasSmtpConfig,
  getResendCooldownSeconds,
  createAndSendOtp,
  verifyEmailOtp,
};
