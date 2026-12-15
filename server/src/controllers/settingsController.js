import { query } from '../db/database.js';

export async function getUserSettings(req, res, next) {
  try {
    const userId = req.user.id;
    const settingsRes = await query(
      `SELECT temperature_unit, currency, weather_mode, manual_city, manual_lat, manual_lon, updated_at
       FROM user_settings WHERE user_id = $1`,
      [userId]
    );
    const tariffRes = await query(
      `SELECT et.currency, et.rate_per_kwh
       FROM energy_tariffs et
       JOIN homes h ON h.id = et.home_id
       WHERE h.user_id = $1 LIMIT 1`,
      [userId]
    );

    res.json({
      settings: settingsRes.rows[0] || {
        temperature_unit: 'C',
        currency: 'USD',
        weather_mode: 'gps',
      },
      tariff: tariffRes.rows[0] || { currency: 'USD', rate_per_kwh: 0.12 },
    });
  } catch (err) {
    next(err);
  }
}

export async function updateUserSettings(req, res, next) {
  try {
    const userId = req.user.id;
    const body = req.body || {};
    const tempUnit = body.temperature_unit === 'F' ? 'F' : 'C';
    const currency = String(body.currency || 'USD').slice(0, 8).toUpperCase();
    const weatherMode = ['gps', 'manual', 'simulation'].includes(body.weather_mode)
      ? body.weather_mode
      : 'gps';
    const manualCity = body.manual_city ? String(body.manual_city).trim() : null;
    const manualLat =
      body.manual_lat !== undefined && body.manual_lat !== null
        ? Number(body.manual_lat)
        : null;
    const manualLon =
      body.manual_lon !== undefined && body.manual_lon !== null
        ? Number(body.manual_lon)
        : null;
    if (
      (manualLat !== null && (!Number.isFinite(manualLat) || manualLat < -90 || manualLat > 90)) ||
      (manualLon !== null && (!Number.isFinite(manualLon) || manualLon < -180 || manualLon > 180))
    ) {
      return res.status(400).json({ error: 'Invalid manual_lat or manual_lon coordinates' });
    }
    const now = new Date().toISOString();

    await query(
      `INSERT INTO user_settings (user_id, temperature_unit, currency, weather_mode, manual_city, manual_lat, manual_lon, updated_at)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
       ON CONFLICT (user_id) DO UPDATE SET
         temperature_unit = EXCLUDED.temperature_unit,
         currency = EXCLUDED.currency,
         weather_mode = EXCLUDED.weather_mode,
         manual_city = EXCLUDED.manual_city,
         manual_lat = EXCLUDED.manual_lat,
         manual_lon = EXCLUDED.manual_lon,
         updated_at = EXCLUDED.updated_at`,
      [userId, tempUnit, currency, weatherMode, manualCity, manualLat, manualLon, now]
    );

    if (body.rate_per_kwh !== undefined) {
      const rate = Math.max(0, Number(body.rate_per_kwh) || 0.12);
      await query(
        `UPDATE energy_tariffs
         SET currency = $1, rate_per_kwh = $2, updated_at = $3
         WHERE home_id IN (SELECT id FROM homes WHERE user_id = $4)`,
        [currency, rate, now, userId]
      );
    }

    res.json({ ok: true });
  } catch (err) {
    next(err);
  }
}
