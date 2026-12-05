import { env } from '../config/env.js';
import { writeStructuredLog } from '../services/loggerService.js';

export function errorHandler(err, req, res, _next) {
  const status = err.statusCode || 500;
  writeStructuredLog({
    level: status >= 500 ? 'error' : 'warn',
    category: err.category || 'api',
    requestId: req.requestId || null,
    message: err.message || 'Internal Server Error',
    meta: { path: req.originalUrl, method: req.method, status },
  });

  res.status(status).json({
    error:
      env.isProduction && status >= 500
        ? 'Internal Server Error'
        : err.message || 'Internal Server Error',
    requestId: req.requestId || null,
  });
}
