import os from 'node:os';
import { env } from '../config/env.js';
import { checkDbHealth, query } from '../db/database.js';
import { mqttService } from '../mqtt/mqttService.js';

const startedAt = Date.now();
let totalRequests = 0;
let errorRequests = 0;
let totalResponseMs = 0;

export function recordApiMetrics(durationMs, statusCode) {
  totalRequests++;
  totalResponseMs += durationMs;
  if (statusCode >= 500) {
    errorRequests++;
  }
}

export async function getSystemMonitoring() {
  const db = await checkDbHealth();
  const mem = process.memoryUsage();
  const cpuLoad = os.loadavg();
  let activeSessions = 0;
  try {
    const sess = await query(
      `SELECT COUNT(*)::int AS cnt FROM refresh_tokens WHERE revoked = FALSE AND expires_at > NOW()`
    );
    activeSessions = sess.rows[0]?.cnt ?? 0;
  } catch {}

  const avgResponseMs =
    totalRequests > 0 ? Number((totalResponseMs / totalRequests).toFixed(2)) : 0;
  const errorRate =
    totalRequests > 0 ? Number(((errorRequests / totalRequests) * 100).toFixed(2)) : 0;

  return {
    environment: env.nodeEnv,
    uptimeSeconds: Math.floor((Date.now() - startedAt) / 1000),
    cpu: {
      cores: os.cpus().length,
      loadAvg1m: cpuLoad[0],
      processCpuUsage: process.cpuUsage(),
    },
    memory: {
      rssMb: Number((mem.rss / (1024 * 1024)).toFixed(2)),
      heapUsedMb: Number((mem.heapUsed / (1024 * 1024)).toFixed(2)),
      systemFreeMb: Number((os.freemem() / (1024 * 1024)).toFixed(2)),
    },
    api: {
      totalRequests,
      errorRequests,
      errorRatePercent: errorRate,
      avgResponseMs,
    },
    activeSessions,
    database: db,
    mqtt: mqttService.getStatus(),
    openRouter: {
      configured: Boolean(env.openRouterApiKey),
      model: env.openRouterModel,
    },
  };
}
