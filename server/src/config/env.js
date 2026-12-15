import dotenv from 'dotenv';
const initialNodeEnv = process.env.NODE_ENV || 'development';
dotenv.config({ override: initialNodeEnv !== 'production' });

const nodeEnv = process.env.NODE_ENV || 'development';

export const env = {
  port: Number(process.env.PORT || 3001),
  nodeEnv,
  isProduction: nodeEnv === 'production',
  isTest: nodeEnv === 'test',
  appVersion: '4.0.0',
  databaseUrl: process.env.DATABASE_URL || '',
  jwtSecret:
    process.env.JWT_SECRET || 'nexus_dev_access_secret_change_in_production',
  jwtPreviousSecret: process.env.JWT_PREVIOUS_SECRET || '',
  jwtRefreshSecret:
    process.env.JWT_REFRESH_SECRET ||
    'nexus_dev_refresh_secret_change_in_production',
  jwtExpiresIn: process.env.JWT_EXPIRES_IN || '1h',
  jwtRefreshExpiresIn: process.env.JWT_REFRESH_EXPIRES_IN || '7d',
  enforceHttps: process.env.ENFORCE_HTTPS === 'true',
  autoStartSimulation:
    process.env.AUTO_START_SIMULATION === 'true' && nodeEnv !== 'production',
  openRouterApiKey: process.env.OPENROUTER_API_KEY || '',
  openRouterModel: process.env.OPENROUTER_MODEL || 'openai/gpt-4o-mini',
  openRouterBaseUrl:
    process.env.OPENROUTER_BASE_URL || 'https://openrouter.ai/api/v1',
  allowedOrigin: process.env.ALLOWED_ORIGIN || '*',
  mqttBrokerUrl: process.env.MQTT_BROKER_URL || 'mqtt://localhost:1883',
  mqttUsername: process.env.MQTT_USERNAME || '',
  mqttPassword: process.env.MQTT_PASSWORD || '',
  mqttEnabled: process.env.MQTT_ENABLED !== 'false',
};

export function validateProductionConfig() {
  if (!env.isProduction) return;
  if (!env.databaseUrl) {
    throw new Error('Production error: DATABASE_URL is required (pg-mem is disabled in production).');
  }
  const weakSecret = (s) =>
    !s ||
    s.length < 24 ||
    s.includes('change_in_production') ||
    s.includes('change_me');
  if (weakSecret(env.jwtSecret)) {
    throw new Error('Production error: JWT_SECRET must be rotated to a strong secret (>= 24 chars).');
  }
  if (weakSecret(env.jwtRefreshSecret)) {
    throw new Error('Production error: JWT_REFRESH_SECRET must be rotated to a strong secret (>= 24 chars).');
  }
  if (env.allowedOrigin === '*') {
    console.warn('[Security] ALLOWED_ORIGIN should be restricted in production.');
  }
}
