import { env } from '../config/env.js';
import { openRouterTools } from '../tools/toolDefinitions.js';

export async function callOpenRouter({ message, language = 'ar', history = [], context = {} }) {
  const systemPrompt = `You are AURA, the intelligent Arabic & English smart home assistant for NEXUS.
Respond concisely in ${language === 'ar' ? 'Arabic' : 'English'}.
Use the provided tools to control devices, activate scenes, create automations, and read sensors.
Never invent device IDs; only use IDs present in the home context below.
Home context: ${JSON.stringify(context)}`;

  const messages = [
    { role: 'system', content: systemPrompt },
    ...history.slice(-8).map((h) => ({
      role: h.role === 'assistant' ? 'assistant' : 'user',
      content: String(h.content || ''),
    })),
    { role: 'user', content: String(message || '') },
  ];

  const response = await fetch(`${env.openRouterBaseUrl}/chat/completions`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${env.openRouterApiKey}`,
      'Content-Type': 'application/json',
      'HTTP-Referer': 'https://nexus-smarthome.local',
      'X-Title': 'NEXUS Smart Home AI',
    },
    body: JSON.stringify({
      model: env.openRouterModel,
      messages,
      tools: openRouterTools,
      tool_choice: 'auto',
    }),
    signal: AbortSignal.timeout(10000),
  });

  if (!response.ok) {
    const errText = await response.text();
    throw new Error(`OpenRouter HTTP ${response.status}: ${errText}`);
  }

  const data = await response.json();
  const choice = data.choices?.[0]?.message || {};
  const rawCalls = choice.tool_calls || [];

  const toolCalls = rawCalls.map((tc) => {
    let parsedArgs = {};
    try {
      parsedArgs = tc.function?.arguments ? JSON.parse(tc.function.arguments) : {};
    } catch {
      parsedArgs = {};
    }
    return {
      name: tc.function?.name,
      arguments: parsedArgs,
    };
  });

  return {
    reply:
      choice.content ||
      (language === 'ar' ? 'تم تنفيذ طلبك.' : 'Your request has been processed.'),
    provider: 'openrouter',
    toolCalls,
  };
}
