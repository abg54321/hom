import crypto from 'node:crypto';
import bcrypt from 'bcryptjs';
import jwt from 'jsonwebtoken';
import { env } from '../config/env.js';
import { query } from '../db/database.js';

const loginAttempts = new Map(); // email -> { count, lockedUntilMs }
const MAX_FAILED_ATTEMPTS = 5;
const LOCKOUT_MS = 15 * 60 * 1000;

function hashToken(token) {
  return crypto.createHash('sha256').update(token).digest('hex');
}

function issueAccessToken(user) {
  return jwt.sign(
    { sub: user.id, email: user.email, role: user.role },
    env.jwtSecret,
    { expiresIn: env.jwtExpiresIn }
  );
}

async function issueRefreshToken(user) {
  const token = crypto.randomBytes(40).toString('hex');
  const id = `rt_${crypto.randomUUID()}`;
  const expiresAt = new Date(Date.now() + 7 * 24 * 60 * 60 * 1000);
  await query(
    `INSERT INTO refresh_tokens (id, user_id, token_hash, expires_at)
     VALUES ($1, $2, $3, $4)`,
    [id, user.id, hashToken(token), expiresAt.toISOString()]
  );
  return token;
}

export async function registerUser({ name, email, password, city, developerKey }) {
  const normalizedEmail = String(email || '').trim().toLowerCase();
  if (!name || String(name).trim().length < 2) {
    const err = new Error('Name must be at least 2 characters');
    err.statusCode = 400;
    throw err;
  }
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(normalizedEmail)) {
    const err = new Error('Valid email is required');
    err.statusCode = 400;
    throw err;
  }
  if (!password || String(password).length < 6) {
    const err = new Error('Password must be at least 6 characters');
    err.statusCode = 400;
    throw err;
  }

  const existing = await query(`SELECT id FROM users WHERE email = $1`, [
    normalizedEmail,
  ]);
  if (existing.rows.length > 0) {
    const err = new Error('Email is already registered');
    err.statusCode = 409;
    throw err;
  }

  const userId = `usr_${crypto.randomUUID()}`;
  const passwordHash = await bcrypt.hash(String(password), 10);
  const expectedDevKey = env.isProduction
    ? process.env.DEVELOPER_KEY
    : process.env.DEVELOPER_KEY || 'SAADI_DEV_2026';
  const role =
    developerKey && expectedDevKey && developerKey === expectedDevKey
      ? 'developer'
      : 'user';

  await query(
    `INSERT INTO users (id, name, email, password_hash, role)
     VALUES ($1, $2, $3, $4, $5)`,
    [userId, String(name).trim(), normalizedEmail, passwordHash, role]
  );

  const homeId = `home_${crypto.randomUUID()}`;
  await query(
    `INSERT INTO homes (id, user_id, name, city)
     VALUES ($1, $2, $3, $4)`,
    [homeId, userId, `${String(name).trim()} Home`, city || null]
  );

  const defaultRooms = [
    ['living', 'غرفة المعيشة', 'Living Room', 'living', false],
    ['bedroom', 'غرفة النوم', 'Bedroom', 'bedroom', false],
    ['kitchen', 'المطبخ', 'Kitchen', 'kitchen', false],
    ['garage', 'الكراج', 'Garage', 'garage', false],
    ['terrace', 'الطارمة', 'Terrace', 'terrace', true],
  ];
  for (const [suffix, nameAr, nameEn, iconKey, isOutdoor] of defaultRooms) {
    await query(
      `INSERT INTO rooms (id, home_id, name_ar, name_en, icon_key, is_outdoor)
       VALUES ($1, $2, $3, $4, $5, $6)`,
      [`${homeId}_${suffix}`, homeId, nameAr, nameEn, iconKey, isOutdoor]
    );
  }

  await query(
    `INSERT INTO energy_tariffs (id, home_id, currency, rate_per_kwh)
     VALUES ($1, $2, 'USD', 0.12)`,
    [`trf_${crypto.randomUUID()}`, homeId]
  );

  await query(
    `INSERT INTO user_settings (user_id, temperature_unit, currency, weather_mode, manual_city)
     VALUES ($1, 'C', 'USD', 'gps', $2)`,
    [userId, city || null]
  );

  await query(
    `INSERT INTO activity_logs (user_id, home_id, event_type, source, description)
     VALUES ($1, $2, 'auth', 'system', 'User account registered')`,
    [userId, homeId]
  );

  const user = { id: userId, name: String(name).trim(), email: normalizedEmail, role };
  const accessToken = issueAccessToken(user);
  const refreshToken = await issueRefreshToken(user);

  return { user, homeId, accessToken, refreshToken };
}

export async function loginUser({ email, password }) {
  const normalizedEmail = String(email || '').trim().toLowerCase();
  const attempt = loginAttempts.get(normalizedEmail);
  if (attempt && attempt.lockedUntilMs && Date.now() < attempt.lockedUntilMs) {
    const err = new Error('Account temporarily locked due to too many failed login attempts');
    err.statusCode = 423;
    throw err;
  }

  const res = await query(
    `SELECT id, name, email, password_hash, role FROM users WHERE email = $1`,
    [normalizedEmail]
  );
  if (res.rows.length === 0) {
    _recordFailedAttempt(normalizedEmail);
    const err = new Error('Invalid email or password');
    err.statusCode = 401;
    throw err;
  }
  const row = res.rows[0];
  const valid = await bcrypt.compare(String(password || ''), row.password_hash);
  if (!valid) {
    _recordFailedAttempt(normalizedEmail);
    const err = new Error('Invalid email or password');
    err.statusCode = 401;
    throw err;
  }
  loginAttempts.delete(normalizedEmail);

  const homeRes = await query(
    `SELECT id FROM homes WHERE user_id = $1 ORDER BY created_at ASC LIMIT 1`,
    [row.id]
  );
  const homeId = homeRes.rows[0]?.id || null;

  const user = { id: row.id, name: row.name, email: row.email, role: row.role };
  const accessToken = issueAccessToken(user);
  const refreshToken = await issueRefreshToken(user);

  return { user, homeId, accessToken, refreshToken };
}

function _recordFailedAttempt(email) {
  const cur = loginAttempts.get(email) || { count: 0, lockedUntilMs: null };
  const nextCount = cur.count + 1;
  loginAttempts.set(email, {
    count: nextCount,
    lockedUntilMs: nextCount >= MAX_FAILED_ATTEMPTS ? Date.now() + LOCKOUT_MS : null,
  });
}

export async function refreshAccessToken(refreshToken) {
  if (!refreshToken) {
    const err = new Error('refreshToken is required');
    err.statusCode = 400;
    throw err;
  }
  const res = await query(
    `SELECT rt.id, rt.user_id, rt.expires_at, rt.revoked, u.name, u.email, u.role
     FROM refresh_tokens rt
     JOIN users u ON u.id = rt.user_id
     WHERE rt.token_hash = $1`,
    [hashToken(refreshToken)]
  );
  if (res.rows.length === 0) {
    const err = new Error('Invalid refresh token');
    err.statusCode = 401;
    throw err;
  }
  const row = res.rows[0];
  if (row.revoked) {
    // Reuse detection: revoke all sessions for this user
    await query(`UPDATE refresh_tokens SET revoked = TRUE WHERE user_id = $1`, [row.user_id]);
    const err = new Error('Refresh token reuse detected; all sessions revoked');
    err.statusCode = 401;
    throw err;
  }
  if (new Date(row.expires_at) < new Date()) {
    const err = new Error('Refresh token expired');
    err.statusCode = 401;
    throw err;
  }

  // Rotate refresh token
  await query(`UPDATE refresh_tokens SET revoked = TRUE WHERE id = $1`, [row.id]);
  const user = { id: row.user_id, name: row.name, email: row.email, role: row.role };
  const accessToken = issueAccessToken(user);
  const newRefreshToken = await issueRefreshToken(user);
  return { accessToken, refreshToken: newRefreshToken };
}

export async function logoutUser(refreshToken) {
  if (!refreshToken) return;
  await query(
    `UPDATE refresh_tokens SET revoked = TRUE WHERE token_hash = $1`,
    [hashToken(refreshToken)]
  );
}

export async function getUserProfile(userId) {
  const res = await query(
    `SELECT id, name, email, role, created_at FROM users WHERE id = $1`,
    [userId]
  );
  if (res.rows.length === 0) {
    const err = new Error('User not found');
    err.statusCode = 404;
    throw err;
  }
  const homes = await query(
    `SELECT id, name, city, latitude, longitude, timezone FROM homes WHERE user_id = $1`,
    [userId]
  );
  return {
    user: res.rows[0],
    homes: homes.rows,
  };
}
