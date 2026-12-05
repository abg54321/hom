import app from './app.js';
import { env, validateProductionConfig } from './config/env.js';
import { initDatabase } from './db/database.js';
import { mqttService } from './mqtt/mqttService.js';
import { simulationEngine } from './simulation/simulationEngine.js';

async function bootstrap() {
  validateProductionConfig();
  const { dbMode } = await initDatabase();
  console.log(`[DB] Initialized in mode: ${dbMode} (${env.nodeEnv})`);
  mqttService.connect();
  if (env.autoStartSimulation) {
    simulationEngine.start();
  }

  const server = app.listen(env.port, () => {
    console.log(`NEXUS Phase 04 backend listening on http://localhost:${env.port}`);
  });

  const shutdown = async () => {
    simulationEngine.stop();
    await mqttService.disconnect();
    server.close(() => process.exit(0));
  };
  process.on('SIGINT', shutdown);
  process.on('SIGTERM', shutdown);
}

bootstrap().catch((err) => {
  console.error('Fatal startup error:', err);
  process.exit(1);
});
