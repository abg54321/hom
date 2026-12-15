import cors from 'cors';
import express from 'express';
import helmet from 'helmet';
import { env } from './config/env.js';
import { openApiSpec } from './docs/openapi.js';
import { errorHandler } from './middleware/errorHandler.js';
import { apiLimiter } from './middleware/rateLimiter.js';
import { requestLogger } from './middleware/requestLogger.js';
import { enforceHttpsInProduction } from './middleware/securityMiddleware.js';
import aiRoutes from './routes/aiRoutes.js';
import arduinoRoutes from './routes/arduinoRoutes.js';
import auraRoutes from './routes/auraRoutes.js';
import authRoutes from './routes/authRoutes.js';
import automationRoutes from './routes/automationRoutes.js';
import dashboardRoutes from './routes/dashboardRoutes.js';
import devRoutes from './routes/devRoutes.js';
import deviceRoutes from './routes/deviceRoutes.js';
import hardwareRoutes from './routes/hardwareRoutes.js';
import healthRoutes from './routes/healthRoutes.js';
import settingsRoutes from './routes/settingsRoutes.js';
import weatherRoutes from './routes/weatherRoutes.js';

const app = express();

app.use(helmet());
app.use(enforceHttpsInProduction);
app.use(cors({ origin: env.allowedOrigin }));
app.use(express.json({ limit: '256kb' }));
app.use(requestLogger);
app.use('/api/arduino', arduinoRoutes);
app.use('/api', apiLimiter);

app.use('/api', healthRoutes);
app.use('/api/auth', authRoutes);
app.use('/api/weather', weatherRoutes);
app.use('/api/devices', deviceRoutes);
app.use('/api/hardware', hardwareRoutes);
app.use('/api/automations', automationRoutes);
app.use('/api/dashboard', dashboardRoutes);
app.use('/api/settings', settingsRoutes);
app.use('/api/ai', aiRoutes);
app.use('/api/aura', auraRoutes);
app.use('/api/dev', devRoutes);

app.get('/api/docs', (_req, res) => {
  res.json(openApiSpec);
});

app.use(errorHandler);

export default app;
