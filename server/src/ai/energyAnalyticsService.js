import crypto from 'node:crypto';
import { query } from '../db/database.js';

const DEFAULT_USD_TO_IQD = 1310;

export async function getSmartEnergyAnalytics(userId) {
  const homeRes = await query(
    `SELECT id, name FROM homes WHERE user_id = $1 ORDER BY created_at ASC LIMIT 1`,
    [userId]
  );
  if (homeRes.rows.length === 0) {
    const err = new Error('Home not found');
    err.statusCode = 404;
    throw err;
  }
  const homeId = homeRes.rows[0].id;

  const tariffRes = await query(
    `SELECT currency, rate_per_kwh FROM energy_tariffs WHERE home_id = $1`,
    [homeId]
  );
  const currency = tariffRes.rows[0]?.currency || 'USD';
  const rate = Number(tariffRes.rows[0]?.rate_per_kwh ?? 0.12);
  const rateIqd = currency === 'IQD' ? rate : Math.round(rate * DEFAULT_USD_TO_IQD);

  const now = new Date();
  const dayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate()).toISOString();
  const weekStart = new Date(now.getTime() - 7 * 24 * 60 * 60 * 1000).toISOString();
  const monthStart = new Date(now.getFullYear(), now.getMonth(), 1).toISOString();

  const sumByPeriod = async (since) => {
    const r = await query(
      `SELECT data_source, COALESCE(SUM(kwh), 0) AS kwh, COUNT(*)::int AS records
       FROM energy_consumption
       WHERE home_id = $1 AND recorded_at >= $2
       GROUP BY data_source`,
      [homeId, since]
    );
    let simulatedKwh = 0;
    let realKwh = 0;
    let records = 0;
    for (const row of r.rows) {
      records += row.records;
      if (row.data_source === 'real') realKwh += Number(row.kwh);
      else simulatedKwh += Number(row.kwh);
    }
    const totalKwh = Number((simulatedKwh + realKwh).toFixed(4));
    return {
      totalKwh,
      simulatedKwh: Number(simulatedKwh.toFixed(4)),
      realKwh: Number(realKwh.toFixed(4)),
      estimatedCostIqd: Math.round(totalKwh * rateIqd),
      records,
    };
  };

  const daily = await sumByPeriod(dayStart);
  const weekly = await sumByPeriod(weekStart);
  const monthly = await sumByPeriod(monthStart);

  const topRes = await query(
    `SELECT d.id, d.name_ar, d.name_en, d.source_mode,
            COALESCE(SUM(ec.kwh), 0) AS kwh
     FROM energy_consumption ec
     JOIN devices d ON d.id = ec.device_id
     WHERE ec.home_id = $1 AND ec.recorded_at >= $2
     GROUP BY d.id, d.name_ar, d.name_en, d.source_mode
     ORDER BY kwh DESC
     LIMIT 1`,
    [homeId, weekStart]
  );

  const topDevice = topRes.rows[0]
    ? {
        id: topRes.rows[0].id,
        nameAr: topRes.rows[0].name_ar,
        nameEn: topRes.rows[0].name_en,
        sourceMode: topRes.rows[0].source_mode,
        kwh: Number(Number(topRes.rows[0].kwh).toFixed(4)),
      }
    : null;

  // Predictive Intelligence (requires at least 3 historical records)
  const hasEnoughData = monthly.records >= 3;
  let prediction;
  if (!hasEnoughData) {
    prediction = {
      hasEnoughData: false,
      messageAr:
        'البيانات التاريخية غير كافية حالياً لتقديم توقع دقيق لاستهلاك الشهر.',
      messageEn:
        'Insufficient historical data to generate an accurate monthly prediction.',
    };
  } else {
    const dayOfMonth = Math.max(1, now.getDate());
    const avgDailyKwh = monthly.totalKwh / dayOfMonth;
    const projectedMonthlyKwh = Number((avgDailyKwh * 30).toFixed(2));
    const projectedCostIqd = Math.round(projectedMonthlyKwh * rateIqd);
    const anomalyDetected = daily.totalKwh > avgDailyKwh * 1.5 && daily.totalKwh > 0.5;
    prediction = {
      hasEnoughData: true,
      projectedMonthlyKwh,
      projectedCostIqd,
      anomalyDetected,
      dataSourceNote:
        monthly.realKwh > 0 && monthly.simulatedKwh > 0
          ? 'mixed_real_and_simulated'
          : monthly.realKwh > 0
          ? 'real_only'
          : 'simulated_only',
    };
  }

  return {
    homeId,
    rateIqdPerKwh: rateIqd,
    daily,
    weekly,
    monthly,
    topDevice,
    prediction,
  };
}

export async function generateProactiveSuggestions(userId) {
  const homeRes = await query(
    `SELECT id FROM homes WHERE user_id = $1 ORDER BY created_at ASC LIMIT 1`,
    [userId]
  );
  if (homeRes.rows.length === 0) return [];
  const homeId = homeRes.rows[0].id;

  const devRes = await query(
    `SELECT d.id, d.name_ar, d.name_en, d.is_on, d.source_mode, dt.code AS type_code
     FROM devices d
     JOIN device_types dt ON dt.id = d.device_type_id
     WHERE d.home_id = $1 AND d.source_mode = 'simulated' AND d.is_online = TRUE`,
    [homeId]
  );
  const onAcs = devRes.rows.filter((d) => d.type_code === 'ac' && d.is_on);
  const onLights = devRes.rows.filter((d) => d.type_code === 'light' && d.is_on);

  if (onAcs.length > 0) {
    const ac = onAcs[0];
    const existing = await query(
      `SELECT id FROM aura_suggestions WHERE user_id = $1 AND status = 'pending' AND title LIKE '%توفير%' LIMIT 1`,
      [userId]
    );
    if (existing.rows.length === 0) {
      await query(
        `INSERT INTO aura_suggestions (id, user_id, home_id, title, reason, suggested_action_json)
         VALUES ($1, $2, $3, $4, $5, $6::jsonb)`,
        [
          `sugg_${crypto.randomUUID()}`,
          userId,
          homeId,
          `توفير طاقة ${ac.name_ar}`,
          'المكيف يعمل بقدرة تبريد عالية؛ تحويله لوضع Auto يقلل الاستهلاك بنسبة 25%.',
          JSON.stringify({
            device_id: ac.id,
            command: 'set_mode',
            params: { mode: 'auto' },
          }),
        ]
      );
    }
  } else if (onLights.length >= 2) {
    const existing = await query(
      `SELECT id FROM aura_suggestions WHERE user_id = $1 AND status = 'pending' LIMIT 1`,
      [userId]
    );
    if (existing.rows.length === 0) {
      await query(
        `INSERT INTO aura_suggestions (id, user_id, home_id, title, reason, suggested_action_json)
         VALUES ($1, $2, $3, $4, $5, $6::jsonb)`,
        [
          `sugg_${crypto.randomUUID()}`,
          userId,
          homeId,
          'تخفيف الإضاءة لتوفير الكهرباء',
          `يوجد ${onLights.length} مصابيح تعمل معاً؛ تفعيل وضع توفير الطاقة يخفض السطوع إلى 40%.`,
          JSON.stringify({ scene: 'energy_saving' }),
        ]
      );
    }
  }

  const list = await query(
    `SELECT * FROM aura_suggestions WHERE user_id = $1 ORDER BY created_at DESC LIMIT 10`,
    [userId]
  );
  return list.rows;
}

export async function respondToSuggestion(userId, suggestionId, decision) {
  const res = await query(
    `SELECT * FROM aura_suggestions WHERE id = $1 AND user_id = $2`,
    [suggestionId, userId]
  );
  if (res.rows.length === 0) {
    const err = new Error('Suggestion not found');
    err.statusCode = 404;
    throw err;
  }
  const sugg = res.rows[0];
  const nextStatus = decision === 'accept' ? 'accepted' : 'rejected';
  await query(
    `UPDATE aura_suggestions SET status = $1 WHERE id = $2`,
    [nextStatus, suggestionId]
  );
  return { ...sugg, status: nextStatus };
}
