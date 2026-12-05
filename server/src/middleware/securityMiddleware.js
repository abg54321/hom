import { env } from '../config/env.js';

export function enforceHttpsInProduction(req, res, next) {
  if (!env.isProduction || !env.enforceHttps) return next();
  const proto = req.headers['x-forwarded-proto'] || (req.secure ? 'https' : 'http');
  if (proto !== 'https') {
    return res.status(403).json({ error: 'HTTPS is required in production' });
  }
  next();
}

export function sanitizeChatInput(req, res, next) {
  const { message } = req.body || {};
  if (typeof message !== 'string' || message.trim().length === 0) {
    return res.status(400).json({ error: 'message is required' });
  }
  if (message.length > 1000) {
    return res.status(400).json({ error: 'message exceeds maximum length' });
  }
  const forbidden = /(;\s*drop\s+table|rm\s+-rf|\$\(|`.*`|<script\b)/i;
  if (forbidden.test(message)) {
    return res.status(400).json({ error: 'Potentially unsafe input rejected' });
  }
  next();
}
