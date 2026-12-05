import crypto from 'node:crypto';
import { writeStructuredLog } from '../services/loggerService.js';
import { recordApiMetrics } from '../services/monitoringService.js';

export function requestLogger(req, res, next) {
  const requestId = req.headers['x-request-id'] || crypto.randomUUID();
  req.requestId = requestId;
  res.setHeader('X-Request-Id', requestId);

  const start = Date.now();
  res.on('finish', () => {
    const ms = Date.now() - start;
    recordApiMetrics(ms, res.statusCode);
    if (res.statusCode >= 500) {
      writeStructuredLog({
        level: 'error',
        category: 'api',
        requestId,
        message: `${req.method} ${req.originalUrl} -> ${res.statusCode} (${ms}ms)`,
      });
    }
  });
  next();
}
