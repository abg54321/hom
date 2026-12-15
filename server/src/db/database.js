import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import pg from 'pg';
import { newDb } from 'pg-mem';
import { env } from '../config/env.js';

const { Pool } = pg;
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const DEFAULT_SNAPSHOT_PATH = path.resolve(__dirname, '../../data/nexus_db_snapshot.json');

let pool = null;
let dbMode = 'uninitialized'; // 'postgresql' | 'pg-mem'
let activeSnapshotPath = null;

const PERSISTED_TABLES = [
  'users',
  'refresh_tokens',
  'homes',
  'rooms',
  'devices',
  'device_readings',
  'energy_consumption',
  'energy_tariffs',
  'user_settings',
  'automation_rules',
  'activity_logs',
  'simulation_logs',
  'aura_conversations',
  'aura_context_memory',
  'aura_suggestions',
  'aura_request_logs',
  'device_pairing_tokens',
];

export async function initDatabase({ forceInMemory = false, snapshotPath } = {}) {
  if (pool) return { pool, dbMode };

  if (!forceInMemory && env.databaseUrl) {
    try {
      const realPool = new Pool({
        connectionString: env.databaseUrl,
        connectionTimeoutMillis: 2500,
      });
      await realPool.query('SELECT 1');
      pool = realPool;
      dbMode = 'postgresql';
      activeSnapshotPath = null;
    } catch (err) {
      if (env.isProduction) {
        throw new Error(
          `[DB] Production PostgreSQL connection failed (${err.message}); refusing to fall back to pg-mem.`
        );
      }
      console.warn(
        `[DB] PostgreSQL unavailable (${err.message}); falling back to embedded pg-mem.`
      );
    }
  }

  if (!pool) {
    if (env.isProduction && !forceInMemory) {
      throw new Error(
        '[DB] Production error: PostgreSQL connection is required (pg-mem is disabled in production).'
      );
    }
    const mem = newDb({ autoCreateForeignKeyIndices: true });
    const adapter = mem.adapters.createPg();
    pool = new adapter.Pool();
    dbMode = 'pg-mem';
    activeSnapshotPath = snapshotPath || (forceInMemory ? null : DEFAULT_SNAPSHOT_PATH);
  }

  await runMigrations(pool);
  await seedDeviceTypes(pool);
  if (dbMode === 'pg-mem' && activeSnapshotPath) {
    await restoreSnapshot(pool, activeSnapshotPath);
  }
  return { pool, dbMode };
}

async function runMigrations(dbPool) {
  const migrationsDir = path.join(__dirname, 'migrations');
  const files = (await fs.readdir(migrationsDir))
    .filter((f) => f.endsWith('.sql'))
    .sort();

  for (const file of files) {
    const sql = await fs.readFile(path.join(migrationsDir, file), 'utf8');
    await dbPool.query(sql);
    await dbPool.query(
      `INSERT INTO schema_migrations (version) VALUES ($1) ON CONFLICT (version) DO NOTHING`,
      [file]
    );
  }
}

async function seedDeviceTypes(dbPool) {
  const types = [
    ['type_light', 'light', 'إضاءة ذكية', 'Lights', 'lighting'],
    ['type_ac', 'ac', 'مكيف هواء', 'Air Conditioners', 'climate'],
    ['type_fan', 'fan', 'مروحة ذكية', 'Fans', 'climate'],
    ['type_plug', 'plug', 'مقبس ذكي', 'Smart Plugs', 'power'],
    ['type_sensor', 'sensor', 'مستشعر', 'Sensors', 'sensing'],
    ['type_door_sensor', 'door_sensor', 'حساس الباب', 'Door Sensor', 'security'],
    ['type_other', 'other', 'أجهزة أخرى', 'Other Devices', 'other'],
  ];
  for (const [id, code, nameAr, nameEn, category] of types) {
    await dbPool.query(
      `INSERT INTO device_types (id, code, name_ar, name_en, category)
       VALUES ($1, $2, $3, $4, $5)
       ON CONFLICT (code) DO NOTHING`,
      [id, code, nameAr, nameEn, category]
    );
  }
}

async function saveSnapshot() {
  if (dbMode !== 'pg-mem' || !activeSnapshotPath || !pool) return;
  try {
    const snapshot = {};
    for (const table of PERSISTED_TABLES) {
      const res = await pool.query(`SELECT * FROM ${table}`);
      snapshot[table] = res.rows;
    }
    await fs.mkdir(path.dirname(activeSnapshotPath), { recursive: true });
    await fs.writeFile(activeSnapshotPath, JSON.stringify(snapshot), 'utf8');
  } catch (err) {
    console.warn('[DB] Snapshot save error:', err.message);
  }
}

async function restoreSnapshot(dbPool, filePath) {
  try {
    const raw = await fs.readFile(filePath, 'utf8');
    const snapshot = JSON.parse(raw);
    for (const table of PERSISTED_TABLES) {
      const rows = snapshot[table];
      if (!Array.isArray(rows) || rows.length === 0) continue;
      for (const row of rows) {
        const cols = Object.keys(row);
        const placeholders = cols.map((_, i) => `$${i + 1}`).join(', ');
        const values = cols.map((c) => {
          const v = row[c];
          if (v !== null && typeof v === 'object' && !(v instanceof Date)) {
            return JSON.stringify(v);
          }
          return v;
        });
        await dbPool.query(
          `INSERT INTO ${table} (${cols.join(', ')}) VALUES (${placeholders}) ON CONFLICT DO NOTHING`,
          values
        );
      }
    }
  } catch {
    // No snapshot file yet on first boot
  }
}

export async function query(text, params = []) {
  if (!pool) {
    await initDatabase();
  }
  const result = await pool.query(text, params);
  if (
    dbMode === 'pg-mem' &&
    activeSnapshotPath &&
    /^\s*(INSERT|UPDATE|DELETE)/i.test(text)
  ) {
    await saveSnapshot();
  }
  return result;
}

export function getDbMode() {
  return dbMode;
}

export async function checkDbHealth() {
  try {
    if (!pool) await initDatabase();
    await pool.query('SELECT 1');
    return { connected: true, mode: dbMode };
  } catch (err) {
    return { connected: false, mode: dbMode, error: err.message };
  }
}

export async function resetPoolForTests() {
  if (pool && typeof pool.end === 'function') {
    try {
      await pool.end();
    } catch {}
  }
  pool = null;
  dbMode = 'uninitialized';
  activeSnapshotPath = null;
}
