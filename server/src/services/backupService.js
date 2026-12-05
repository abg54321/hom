import { execFile } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';
import { env } from '../config/env.js';
import { getDbMode, query } from '../db/database.js';
import { writeStructuredLog } from './loggerService.js';

const execFileAsync = promisify(execFile);

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const BACKUP_DIR = path.resolve(__dirname, '../../backups');
const MAX_BACKUPS = 7;

const BACKUP_TABLES = [
  'users',
  'homes',
  'rooms',
  'devices',
  'device_readings',
  'energy_consumption',
  'energy_tariffs',
  'user_settings',
  'automation_rules',
  'activity_logs',
];

export async function createBackup({ backupDir = BACKUP_DIR } = {}) {
  await fs.mkdir(backupDir, { recursive: true });

  // Use native pg_dump when connected to a real PostgreSQL instance and pg_dump is installed
  if (getDbMode() === 'postgresql' && env.databaseUrl) {
    try {
      const dumpName = `nexus_pg_${Date.now()}.dump`;
      const dumpPath = path.join(backupDir, dumpName);
      await execFileAsync('pg_dump', ['--format=custom', `--file=${dumpPath}`, env.databaseUrl]);
      const buf = await fs.readFile(dumpPath);
      const checksum = crypto.createHash('sha256').update(buf).digest('hex');
      await writeStructuredLog({
        level: 'info',
        category: 'database',
        message: `PostgreSQL pg_dump created: ${dumpName}`,
        meta: { checksum },
      });
      return {
        fileName: dumpName,
        fullPath: dumpPath,
        checksum,
        format: 'pg_dump_custom',
        createdAt: new Date().toISOString(),
      };
    } catch (err) {
      await writeStructuredLog({
        level: 'warn',
        category: 'database',
        message: `pg_dump unavailable, using JSON backup fallback: ${err.message}`,
      });
    }
  }

  const data = {};
  for (const table of BACKUP_TABLES) {
    const res = await query(`SELECT * FROM ${table}`);
    data[table] = res.rows;
  }

  const payload = JSON.stringify(data);
  const checksum = crypto.createHash('sha256').update(payload).digest('hex');
  const envelope = {
    version: '4.0.0',
    createdAt: new Date().toISOString(),
    checksum,
    tables: data,
  };

  const fileName = `nexus_backup_${Date.now()}.json`;
  const fullPath = path.join(backupDir, fileName);
  await fs.writeFile(fullPath, JSON.stringify(envelope, null, 2), 'utf8');

  // Backup Rotation: keep last MAX_BACKUPS
  const files = (await fs.readdir(backupDir))
    .filter((f) => f.startsWith('nexus_backup_') && f.endsWith('.json'))
    .sort();
  while (files.length > MAX_BACKUPS) {
    const oldest = files.shift();
    await fs.unlink(path.join(backupDir, oldest)).catch(() => {});
  }

  await writeStructuredLog({
    level: 'info',
    category: 'database',
    message: `Backup created: ${fileName}`,
    meta: { checksum },
  });

  return { fileName, fullPath, checksum, createdAt: envelope.createdAt };
}

export function resolveSafeBackupPath(fileName, { backupDir = BACKUP_DIR } = {}) {
  const cleanName = path.basename(String(fileName || ''));
  const isJson = cleanName.startsWith('nexus_backup_') && cleanName.endsWith('.json');
  const isDump = cleanName.startsWith('nexus_pg_') && cleanName.endsWith('.dump');
  if (!isJson && !isDump) {
    const err = new Error('Invalid backup file name');
    err.statusCode = 400;
    throw err;
  }
  return path.resolve(backupDir, cleanName);
}

export async function restoreBackup(fullPath, { queryFn = query, targetDatabaseUrl } = {}) {
  if (fullPath.endsWith('.dump')) {
    const dbUrl = targetDatabaseUrl || env.databaseUrl;
    if (!dbUrl) {
      throw new Error('Target PostgreSQL DATABASE_URL is required for .dump restore');
    }
    await execFileAsync('pg_restore', ['--clean', '--if-exists', '--dbname', dbUrl, fullPath]);
    await writeStructuredLog({
      level: 'info',
      category: 'database',
      message: `PostgreSQL pg_restore completed: ${path.basename(fullPath)}`,
    });
    return { ok: true, format: 'pg_dump_custom' };
  }

  const raw = await fs.readFile(fullPath, 'utf8');
  const envelope = JSON.parse(raw);
  const expected = crypto
    .createHash('sha256')
    .update(JSON.stringify(envelope.tables))
    .digest('hex');
  if (envelope.checksum !== expected) {
    throw new Error('Backup checksum verification failed');
  }

  let restoredRows = 0;
  for (const table of BACKUP_TABLES) {
    const rows = envelope.tables[table] || [];
    for (const row of rows) {
      const cols = Object.keys(row);
      if (cols.length === 0) continue;
      const placeholders = cols.map((_, i) => `$${i + 1}`).join(', ');
      const values = cols.map((c) => {
        const v = row[c];
        if (v !== null && typeof v === 'object' && !(v instanceof Date)) {
          return JSON.stringify(v);
        }
        return v;
      });
      await queryFn(
        `INSERT INTO ${table} (${cols.join(', ')}) VALUES (${placeholders}) ON CONFLICT DO NOTHING`,
        values
      );
      restoredRows++;
    }
  }

  await writeStructuredLog({
    level: 'info',
    category: 'database',
    message: `Backup restored: ${path.basename(fullPath)}`,
    meta: { restoredRows },
  });

  return { ok: true, restoredRows };
}

export async function listBackups({ backupDir = BACKUP_DIR } = {}) {
  try {
    const files = (await fs.readdir(backupDir))
      .filter((f) => f.startsWith('nexus_backup_') && f.endsWith('.json'))
      .sort()
      .reverse();
    return files;
  } catch {
    return [];
  }
}
