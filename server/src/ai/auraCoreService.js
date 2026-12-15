import { env } from '../config/env.js';
import { query } from '../db/database.js';
import { executeBackendScene } from '../services/automationService.js';
import { sendDeviceCommand } from '../services/deviceService.js';
import { getAuraConfig } from './auraConfigService.js';
import {
  generateProactiveSuggestions,
  getSmartEnergyAnalytics,
} from './energyAnalyticsService.js';
import { parseIraqiCommand } from './iraqiNluParser.js';

async function logAiRequest({
  userId,
  provider,
  model,
  promptTokens = 0,
  completionTokens = 0,
  responseTimeMs = 0,
  status = 'ok',
  errorMessage = null,
}) {
  try {
    await query(
      `INSERT INTO aura_request_logs (user_id, provider, model, prompt_tokens, completion_tokens, response_time_ms, status, error_message)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8)`,
      [
        userId,
        provider,
        model,
        promptTokens,
        completionTokens,
        responseTimeMs,
        status,
        errorMessage,
      ]
    );
  } catch {}
}

async function setContextMemory(userId, homeId, { pendingIntent = null, pendingDeviceType = null, pendingParams = null, lastRoomId = null, lastDeviceId = null } = {}) {
  await query(
    `INSERT INTO aura_context_memory (user_id, home_id, pending_intent, pending_device_type, pending_params_json, last_room_id, last_device_id, updated_at)
     VALUES ($1, $2, $3, $4, $5::jsonb, $6, $7, NOW())
     ON CONFLICT (user_id) DO UPDATE SET
       home_id = EXCLUDED.home_id,
       pending_intent = EXCLUDED.pending_intent,
       pending_device_type = EXCLUDED.pending_device_type,
       pending_params_json = EXCLUDED.pending_params_json,
       last_room_id = COALESCE(EXCLUDED.last_room_id, aura_context_memory.last_room_id),
       last_device_id = COALESCE(EXCLUDED.last_device_id, aura_context_memory.last_device_id),
       updated_at = NOW()`,
    [
      userId,
      homeId,
      pendingIntent,
      pendingDeviceType,
      pendingParams ? JSON.stringify(pendingParams) : null,
      lastRoomId,
      lastDeviceId,
    ]
  );
}

export async function processAuraMessage(userId, message) {
  const started = Date.now();
  const homeRes = await query(
    `SELECT id, name, city FROM homes WHERE user_id = $1 ORDER BY created_at ASC LIMIT 1`,
    [userId]
  );
  if (homeRes.rows.length === 0) {
    const err = new Error('Home not found');
    err.statusCode = 404;
    throw err;
  }
  const home = homeRes.rows[0];

  const rooms = (
    await query(`SELECT id, name_ar, name_en, icon_key FROM rooms WHERE home_id = $1`, [home.id])
  ).rows;
  const devices = (
    await query(
      `SELECT d.id, d.room_id, d.name_ar, d.name_en, d.source_mode, d.is_online, d.is_on, d.is_verified, d.state_json,
              dt.code AS type_code
       FROM devices d
       JOIN device_types dt ON dt.id = d.device_type_id
       WHERE d.home_id = $1`,
      [home.id]
    )
  ).rows;
  const rawCtxMem = (
    await query(`SELECT * FROM aura_context_memory WHERE user_id = $1`, [userId])
  ).rows[0];
  // Expire pending multi-turn clarification after 5 minutes while preserving last room/device context
  const ctxMem =
    rawCtxMem &&
    rawCtxMem.pending_intent &&
    rawCtxMem.updated_at &&
    Date.now() - new Date(rawCtxMem.updated_at).getTime() > 5 * 60 * 1000
      ? {
          ...rawCtxMem,
          pending_intent: null,
          pending_device_type: null,
          pending_params_json: null,
        }
      : rawCtxMem;

  await query(
    `INSERT INTO aura_conversations (user_id, home_id, role, content) VALUES ($1, $2, 'user', $3)`,
    [userId, home.id, message]
  );

  const config = getAuraConfig();
  let providerUsed = 'iraqi_nlu';
  let structuredIntent = parseIraqiCommand(message, {
    rooms,
    devices,
    contextMemory: ctxMem,
  });

  // Optionally enrich via OpenRouter if key is configured and local NLU returned unknown
  if (env.openRouterApiKey && structuredIntent.intent === 'unknown') {
    try {
      const resp = await fetch(`${env.openRouterBaseUrl}/chat/completions`, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${env.openRouterApiKey}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          model: config.model,
          temperature: config.temperature,
          messages: [
            {
              role: 'system',
              content: `${config.systemPrompt}\nHome: ${home.name}, Rooms: ${JSON.stringify(rooms)}, Devices: ${JSON.stringify(devices)}`,
            },
            { role: 'user', content: message },
          ],
        }),
        signal: AbortSignal.timeout(8000),
      });
      if (resp.ok) {
        const data = await resp.json();
        const replyText = String(data.choices?.[0]?.message?.content || '').trim();
        if (replyText) {
          providerUsed = 'openrouter';
          const elapsed = Date.now() - started;
          await logAiRequest({
            userId,
            provider: 'openrouter',
            model: config.model,
            promptTokens: data.usage?.prompt_tokens ?? 0,
            completionTokens: data.usage?.completion_tokens ?? 0,
            responseTimeMs: elapsed,
          });
          await query(
            `INSERT INTO aura_conversations (user_id, home_id, role, content, execution_status)
             VALUES ($1, $2, 'assistant', $3, 'ok')`,
            [userId, home.id, replyText]
          );
          const suggestions = await generateProactiveSuggestions(userId);
          return {
            reply: replyText,
            provider: 'openrouter',
            structuredIntent,
            executionStatus: 'ok',
            suggestions,
          };
        }
      } else {
        await logAiRequest({
          userId,
          provider: 'openrouter',
          model: config.model,
          responseTimeMs: Date.now() - started,
          status: 'error',
          errorMessage: `HTTP ${resp.status}`,
        });
      }
    } catch (err) {
      await logAiRequest({
        userId,
        provider: 'openrouter',
        model: config.model,
        responseTimeMs: Date.now() - started,
        status: 'error',
        errorMessage: err.message,
      });
    }
  }

  // Handle intents safely through Backend
  let reply = '';
  let executionStatus = 'ok';
  let requiresConfirmation = false;
  let pendingAction = null;
  let analyticsCard = null;
  let actionCard = null;

  const intent = structuredIntent.intent;

  if (intent === 'energy_report' || intent === 'top_energy_device' || intent === 'predict_energy') {
    const analytics = await getSmartEnergyAnalytics(userId);
    analyticsCard = analytics;
    if (intent === 'top_energy_device') {
      reply = analytics.topDevice
        ? `أكثر جهاز يستهلك كهرباء هذا الأسبوع هو ${analytics.topDevice.nameAr} (${analytics.topDevice.kwh} kWh - وضع ${analytics.topDevice.sourceMode === 'real' ? 'حقيقي' : 'محاكاة'}).`
        : 'لا توجد بيانات استهلاك مسجلة للأجهزة بعد.';
    } else if (intent === 'predict_energy') {
      reply = analytics.prediction.hasEnoughData
        ? `الاستهلاك الشهري المتوقع: ${analytics.prediction.projectedMonthlyKwh} kWh بتكلفة تقديرية ${analytics.prediction.projectedCostIqd} دينار عراقي.`
        : analytics.prediction.messageAr;
    } else {
      reply = `استهلاك اليوم: ${analytics.daily.totalKwh} kWh (محاكاة: ${analytics.daily.simulatedKwh}، حقيقي: ${analytics.daily.realKwh}) — التكلفة التقديرية: ${analytics.daily.estimatedCostIqd} د.ع.`;
    }
  } else if (intent === 'room_temperature') {
    const targetRoomId = structuredIntent.room_id || ctxMem?.last_room_id;
    const sensor =
      devices.find(
        (d) =>
          d.type_code === 'sensor' &&
          (!targetRoomId || d.room_id === targetRoomId)
      ) || devices.find((d) => d.type_code === 'sensor');
    if (sensor && sensor.state_json?.temperature !== undefined) {
      reply = `درجة الحرارة الحالية في ${sensor.name_ar} هي ${sensor.state_json.temperature}°C (الرطوبة ${sensor.state_json.humidity ?? '--'}%).`;
    } else {
      reply = 'لا يوجد حساس حرارة مسجل في هذه الغرفة حالياً.';
      executionStatus = 'not_found';
    }
  } else if (intent === 'clarify_device') {
    reply = 'أي جهاز تقصد؟ يرجى ذكر اسم الجهاز أو الغرفة بوضوح.';
    executionStatus = 'needs_clarification';
  } else if (intent === 'home_status') {
    const onCount = devices.filter((d) => d.is_on).length;
    const simCount = devices.filter((d) => d.source_mode === 'simulated').length;
    const realCount = devices.filter((d) => d.source_mode === 'real').length;
    reply = `منزل ${home.name}: لديك ${devices.length} جهاز (${simCount} محاكاة، ${realCount} حقيقي)، والمشتغلة حالياً ${onCount}.`;
  } else if (structuredIntent.requires_confirmation) {
    requiresConfirmation = true;
    pendingAction = structuredIntent;
    executionStatus = 'awaiting_confirmation';
    reply =
      intent === 'turn_off_all'
        ? 'هل أنت متأكد من إطفاء جميع الأجهزة المحاكية؟ يرجى التأكيد.'
        : 'هذا الإجراء حساس. يرجى تأكيد التنفيذ.';
  } else if (
    ['turn_on', 'turn_off', 'set_temperature', 'set_brightness'].includes(intent)
  ) {
    let candidates = devices;
    if (structuredIntent.device_id) {
      candidates = devices.filter((d) => d.id === structuredIntent.device_id);
    } else {
      if (structuredIntent.device_type) {
        candidates = candidates.filter((d) => d.type_code === structuredIntent.device_type);
      }
      if (structuredIntent.room_id) {
        candidates = candidates.filter((d) => d.room_id === structuredIntent.room_id);
      } else if (candidates.length > 1) {
        // Multi-turn clarification! Save context memory and ask which room
        await setContextMemory(userId, home.id, {
          pendingIntent: intent,
          pendingDeviceType: structuredIntent.device_type,
          pendingParams: {
            temperature: structuredIntent.temperature,
            brightness: structuredIntent.brightness,
          },
        });
        const typeLabel =
          structuredIntent.device_type === 'ac' ? 'المكيف' : 'الجهاز';
        reply = `بأي غرفة تريد التحكم بـ ${typeLabel}؟`;
        executionStatus = 'needs_clarification';
        candidates = [];
      }
    }

    if (executionStatus !== 'needs_clarification') {
      if (candidates.length === 0) {
        reply = 'لم أجد جهازاً مطابقاً في قاعدة بيانات منزلك.';
        executionStatus = 'not_found';
      } else {
        const target = candidates[0];
        if (target.source_mode === 'real' && !target.is_verified) {
          reply = `لا يمكن تنفيذ الأمر على ${target.name_ar} حالياً لأنه جهاز REAL غير موثّق.`;
          executionStatus = 'blocked_real_device';
        } else if (!target.is_online || target.source_mode === 'offline') {
          reply = `تعذر تنفيذ الأمر: الجهاز ${target.name_ar} غير متصل (OFFLINE).`;
          executionStatus = 'failed_offline';
        } else {
          const cmd =
            intent === 'set_temperature'
              ? 'set_temperature'
              : intent === 'set_brightness'
              ? 'set_brightness'
              : intent;
          const params = {};
          if (structuredIntent.temperature) params.temperature = structuredIntent.temperature;
          if (structuredIntent.brightness !== undefined) {
            params.brightness = structuredIntent.brightness;
          }
          const execRes = await sendDeviceCommand(userId, target.id, cmd, params);
          await setContextMemory(userId, home.id, {
            lastRoomId: target.room_id,
            lastDeviceId: target.id,
          });
          actionCard = execRes.device;
          if (execRes.hardwareAcknowledged === false) {
            executionStatus = 'pending_hardware_ack';
            reply = `تم إرسال الأمر إلى الجهاز الفعلي ${target.name_ar} عبر MQTT، وبانتظار تأكيد التنفيذ من الهاردوير.`;
          } else {
            reply = `تم تنفيذ الأمر على ${target.name_ar} بنجاح.`;
          }
        }
      }
    }
  } else if (intent === 'turn_off_type') {
    const targets = devices.filter(
      (d) =>
        d.type_code === structuredIntent.device_type &&
        d.source_mode === 'simulated' &&
        d.is_online
    );
    for (const t of targets) {
      await sendDeviceCommand(userId, t.id, 'turn_off');
    }
    reply =
      targets.length > 0
        ? `تم إطفاء ${targets.length} جهاز محاكي بنجاح.`
        : 'لا توجد أجهزة محاكية متصلة مطابقة لإطفائها.';
  } else if (intent === 'activate_scene') {
    const res = await executeBackendScene(userId, structuredIntent.scene);
    reply = `تم تفعيل المشهد (${structuredIntent.scene}) على ${res.executedCount} أجهزة محاكية.`;
  } else {
    reply =
      'أنا AURA، مساعدتك الذكية. يمكنك سؤالي باللهجة العراقية مثل: "شغل ضويات الصالة"، "خلي المكيف على 24"، أو "شكد مستهلكين كهرباء اليوم؟".';
  }

  await logAiRequest({
    userId,
    provider: providerUsed,
    model: providerUsed === 'openrouter' ? config.model : 'aura-iraqi-nlu',
    responseTimeMs: Date.now() - started,
    status: executionStatus,
  });

  await query(
    `INSERT INTO aura_conversations (user_id, home_id, role, content, structured_intent_json, execution_status)
     VALUES ($1, $2, 'assistant', $3, $4::jsonb, $5)`,
    [
      userId,
      home.id,
      reply,
      JSON.stringify(structuredIntent),
      executionStatus,
    ]
  );

  const suggestions = await generateProactiveSuggestions(userId);

  return {
    reply,
    provider: providerUsed,
    structuredIntent,
    executionStatus,
    requiresConfirmation,
    pendingAction,
    actionCard,
    analyticsCard,
    suggestions,
  };
}

export async function confirmAuraAction(userId, pendingAction) {
  if (!pendingAction) {
    const err = new Error('pendingAction is required');
    err.statusCode = 400;
    throw err;
  }
  const devices = (
    await query(
      `SELECT d.id, d.source_mode, d.is_online
       FROM devices d
       JOIN homes h ON h.id = d.home_id
       WHERE h.user_id = $1 AND d.source_mode = 'simulated' AND d.is_online = TRUE`,
      [userId]
    )
  ).rows;

  if (pendingAction.intent === 'turn_off_all') {
    for (const d of devices) {
      await sendDeviceCommand(userId, d.id, 'turn_off');
    }
    return {
      ok: true,
      reply: `تم تأكيد وإطفاء ${devices.length} أجهزة محاكية بنجاح.`,
    };
  }
  if (pendingAction.intent === 'activate_scene' && pendingAction.scene) {
    const res = await executeBackendScene(userId, pendingAction.scene);
    return {
      ok: true,
      reply: `تم تفعيل المشهد على ${res.executedCount} أجهزة محاكية.`,
    };
  }
  return { ok: false, reply: 'إجراء غير معروف.' };
}
