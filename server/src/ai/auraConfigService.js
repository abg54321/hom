import { env } from '../config/env.js';

const runtimeConfig = {
  model: env.openRouterModel,
  temperature: 0.2,
  systemPrompt:
    'You are AURA, the intelligent Iraqi Arabic & English smart home assistant for NEXUS. Understand Iraqi dialect, analyze home context, and return safe structured commands.',
};

export function getAuraConfig() {
  return {
    model: runtimeConfig.model,
    temperature: runtimeConfig.temperature,
    systemPrompt: runtimeConfig.systemPrompt,
    openRouterConfigured: Boolean(env.openRouterApiKey),
  };
}

export function updateAuraConfig({ model, temperature, systemPrompt }) {
  if (model && String(model).trim().length > 0) {
    runtimeConfig.model = String(model).trim();
  }
  if (temperature !== undefined) {
    const t = Number(temperature);
    if (!Number.isNaN(t) && t >= 0 && t <= 1.5) {
      runtimeConfig.temperature = t;
    }
  }
  if (systemPrompt && String(systemPrompt).trim().length > 0) {
    runtimeConfig.systemPrompt = String(systemPrompt).trim();
  }
  return getAuraConfig();
}
