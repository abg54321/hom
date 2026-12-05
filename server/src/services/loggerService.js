import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const LOG_DIR = path.resolve(__dirname, '../../logs');
const LOG_FILE = path.join(LOG_DIR, 'nexus.log');
const MAX_LOG_BYTES = 5 * 1024 * 1024; // 5 MB

const SENSITIVE_KEYS = new Set([
  'password',
  'password_hash',
  'token',
  'accesstoken',
  'refreshtoken',
  'authorization',
  'apikey',
  'openrouter_api_key',
  'jwt_secret',
  'developerkey',
]);

const recentErrors = [];

export function redactSecrets(obj) {
  if (obj === null || obj === undefined) return obj;
  if (typeof obj === 'string') {
    return obj.replace(/sk-or-v1-[a-zA-Z0-9_-]+/g, '[REDACTED_KEY]');
  }
  if (Array.isArray(obj)) return obj.map(redactSecrets);
  if (typeof obj === 'object') {
    const out = {};
    for (const [k, v] of Object.entries(obj)) {
      if (SENSITIVE_KEYS.has(k.toLowerCase())) {
        out[k] = '[REDACTED]';
      } else {
        out[k] = redactSecrets(v);
      }
    }
    return out;
  }
  return obj;
}

async function rotateIfNeeded() {
  try {
    const st = await fs.stat(LOG_FILE);
    if (st.size >= MAX_LOG_BYTES) {
      const rotated = path.join(LOG_DIR, `nexus.${Date.now()}.log`);
      await fs.rename(LOG_FILE, rotated);
      const files = (await fs.readdir(LOG_DIR))
        .filter((f) => f.startsWith('nexus.') && f.endsWith('.log'))
        .sort();
      while (files.length > 5) {
        const oldest = files.shift();
        await fs.unlink(path.join(LOG_DIR, oldest)).catch(() => {});
      }
    }
  } catch {}
}

export async function writeStructuredLog({
  level = 'info',
  category = 'api',
  requestId = null,
  message,
  meta = {},
}) {
  const entry = {
    ts: new Date().toISOString(),
    level,
    category,
    requestId,
    message: redactSecrets(String(message || '')),
    meta: redactSecrets(meta),
  };

  if (level === 'error') {
    recentErrors.unshift(entry);
    if (recentErrors.length > 100) recentErrors.pop();
  }

  try {
    await fs.mkdir(LOG_DIR, { recursive: true });
    await rotateIfNeeded();
    await fs.appendFile(LOG_FILE, `${JSON.stringify(entry)}\n`, 'utf8');
  } catch {}
}

export function getRecentErrorLogs(limit = 30) {
  return recentErrors.slice(0, limit);
}
