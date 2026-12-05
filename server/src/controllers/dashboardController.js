import { query } from '../db/database.js';

export async function getDashboardSummary(req, res, next) {
  try {
    const userId = req.user.id;
    const homeRes = await query(
      `SELECT id, name, city, latitude, longitude FROM homes WHERE user_id = $1 ORDER BY created_at ASC LIMIT 1`,
      [userId]
    );
    if (homeRes.rows.length === 0) {
      return res.status(404).json({ error: 'Home not found' });
    }
    const home = homeRes.rows[0];

    const devicesRes = await query(
      `SELECT id, source_mode, is_online, is_on FROM devices WHERE home_id = $1`,
      [home.id]
    );
    const devices = devicesRes.rows;
    const realConnected = devices.filter(
      (d) => d.source_mode === 'real' && d.is_online
    ).length;
    const simulatedCount = devices.filter(
      (d) => d.source_mode === 'simulated'
    ).length;
    const offlineCount = devices.filter(
      (d) => d.source_mode === 'offline' || !d.is_online
    ).length;

    const now = new Date();
    const startOfDay = new Date(now.getFullYear(), now.getMonth(), now.getDate()).toISOString();
    const startOfMonth = new Date(now.getFullYear(), now.getMonth(), 1).toISOString();

    const dailyRes = await query(
      `SELECT COALESCE(SUM(kwh), 0) AS kwh, COALESCE(SUM(cost), 0) AS cost
       FROM energy_consumption WHERE home_id = $1 AND recorded_at >= $2`,
      [home.id, startOfDay]
    );
    const monthlyRes = await query(
      `SELECT COALESCE(SUM(kwh), 0) AS kwh, COALESCE(SUM(cost), 0) AS cost
       FROM energy_consumption WHERE home_id = $1 AND recorded_at >= $2`,
      [home.id, startOfMonth]
    );
    const latestPowerRes = await query(
      `SELECT watts, recorded_at, data_source FROM energy_consumption
       WHERE home_id = $1 ORDER BY recorded_at DESC LIMIT 1`,
      [home.id]
    );
    const tariffRes = await query(
      `SELECT currency, rate_per_kwh FROM energy_tariffs WHERE home_id = $1`,
      [home.id]
    );

    res.json({
      home,
      devices: {
        total: devices.length,
        realConnected,
        simulated: simulatedCount,
        offline: offlineCount,
      },
      energy: {
        currentWatts: Number(latestPowerRes.rows[0]?.watts ?? 0),
        dataSource: latestPowerRes.rows[0]?.data_source ?? 'none',
        dailyKwh: Number(dailyRes.rows[0]?.kwh ?? 0),
        monthlyKwh: Number(monthlyRes.rows[0]?.kwh ?? 0),
        currency: tariffRes.rows[0]?.currency ?? 'USD',
        ratePerKwh: Number(tariffRes.rows[0]?.rate_per_kwh ?? 0.12),
      },
      updatedAt: new Date().toISOString(),
    });
  } catch (err) {
    next(err);
  }
}
