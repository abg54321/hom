import jwt from 'jsonwebtoken';
import { env } from '../config/env.js';

export function requireAuth(req, res, next) {
  const header = req.headers.authorization || '';
  if (!header.startsWith('Bearer ')) {
    return res.status(401).json({ error: 'Authorization Bearer token required' });
  }
  const token = header.slice(7).trim();
  const secrets = [env.jwtSecret];
  if (env.jwtPreviousSecret) secrets.push(env.jwtPreviousSecret);

  for (const secret of secrets) {
    try {
      const payload = jwt.verify(token, secret);
      req.user = {
        id: payload.sub,
        email: payload.email,
        role: payload.role || 'user',
      };
      return next();
    } catch {}
  }

  return res.status(401).json({ error: 'Invalid or expired access token' });
}
