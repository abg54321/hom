/**
 * Iraqi Dialect & Dynamic DB-Aware Natural Language Command Engine
 */

function normalizeArabic(text) {
  return String(text || '')
    .toLowerCase()
    .replace(/[أإآ]/g, 'ا')
    .replace(/ة/g, 'ه')
    .replace(/ى/g, 'ي')
    .replace(/[ًٌٍَُِّْ]/g, '')
    .trim();
}

function findRoomInText(normText, rooms) {
  const roomSynonyms = {
    living: ['صاله', 'معيشه', 'استقبال', 'living'],
    bedroom: ['نوم', 'غرفه النوم', 'bedroom'],
    kitchen: ['مطبخ', 'kitchen'],
    garage: ['كراج', 'garage'],
    terrace: ['طارمه', 'سطح', 'حديقه', 'terrace'],
  };

  for (const r of rooms) {
    const ar = normalizeArabic(r.name_ar);
    const en = normalizeArabic(r.name_en);
    if (normText.includes(ar) || normText.includes(en)) {
      return r;
    }
    for (const [key, words] of Object.entries(roomSynonyms)) {
      if (en.includes(key) || r.icon_key === key) {
        if (words.some((w) => normText.includes(w))) {
          return r;
        }
      }
    }
  }
  return null;
}

function detectDeviceType(normText) {
  if (/(ضو|ضويات|كلوب|كلوبات|اناره|مصباح|light|lights)/.test(normText)) {
    return 'light';
  }
  if (/(مكيف|سبلت|تبريد|تكييف|برد|ac|air)/.test(normText)) {
    return 'ac';
  }
  if (/(مروحه|بنكه|fan)/.test(normText)) {
    return 'fan';
  }
  if (/(مقبس|بلك|سويج|plug)/.test(normText)) {
    return 'plug';
  }
  if (/(باب|door)/.test(normText)) {
    return 'door_sensor';
  }
  if (/(حساس|حراره|رطوبه|sensor)/.test(normText)) {
    return 'sensor';
  }
  return null;
}

export function parseIraqiCommand(rawText, { rooms = [], devices = [], contextMemory = null } = {}) {
  const norm = normalizeArabic(rawText);

  // 1. Check if user is answering a pending clarification (e.g. room name)
  if (contextMemory?.pending_intent) {
    const matchedRoom = findRoomInText(norm, rooms);
    if (matchedRoom) {
      return {
        intent: contextMemory.pending_intent,
        device_type: contextMemory.pending_device_type,
        room: matchedRoom.name_en,
        room_id: matchedRoom.id,
        ...(contextMemory.pending_params_json || {}),
        requires_confirmation: false,
        resolvedFromContext: true,
      };
    }
  }

  // 2. Energy & Analytics queries
  if (/(استهلاك|كهرباء|شكد مستهلك|فاتوره|كيلوواط|energy|kwh)/.test(norm)) {
    if (/(اكثر|اعلى|يا جهاز|most)/.test(norm)) {
      return { intent: 'top_energy_device', requires_confirmation: false };
    }
    if (/(توقع|تقدير|جاي|الشهر|predict|forecast)/.test(norm)) {
      return { intent: 'predict_energy', requires_confirmation: false };
    }
    return { intent: 'energy_report', requires_confirmation: false };
  }

  // 2b. Room temperature query ("شنو درجة حرارة الغرفة؟")
  const matchedRoomEarly = findRoomInText(norm, rooms);
  if (
    /(شنو|شكد|كم|what)/.test(norm) &&
    /(حراره|درجه حراره|temperature)/.test(norm)
  ) {
    return {
      intent: 'room_temperature',
      room_id: matchedRoomEarly?.id || null,
      requires_confirmation: false,
    };
  }

  // 3. Home status
  if (/(حاله البيت|وضع البيت|شنو الاجهزه|status|home status)/.test(norm)) {
    return { intent: 'home_status', requires_confirmation: false };
  }

  // 4. Scenes
  if (/(وضع النوم|مشهد النوم|sleep)/.test(norm)) {
    return { intent: 'activate_scene', scene: 'sleep', requires_confirmation: false };
  }
  if (/(وضع الخروج|مشهد الخروج|away)/.test(norm)) {
    return { intent: 'activate_scene', scene: 'away', requires_confirmation: true };
  }
  if (/(توفير الطاقه|ما نحتاجها|توفير|eco|energy saving)/.test(norm)) {
    return { intent: 'activate_scene', scene: 'energy_saving', requires_confirmation: false };
  }

  // 5. Bulk all devices off (requires confirmation!)
  if (/(كل الاجهزه|جميع الاجهزه|كلشي|all devices)/.test(norm) && /(طفي|اطفاء|وقف|off)/.test(norm)) {
    return {
      intent: 'turn_off_all',
      requires_confirmation: true,
    };
  }

  // 6. Specific device / room commands
  const matchedRoom = findRoomInText(norm, rooms);
  let deviceType = detectDeviceType(norm);

  // "برد الغرفة" implies AC cooling
  if (!deviceType && /(برد|تدفئه|دفي)/.test(norm)) {
    deviceType = 'ac';
  }

  const tempMatch = norm.match(/\b(1[6-9]|2[0-9]|30)\b/);
  const pctMatch = norm.match(/\b([0-9]{1,2}|100)\s*%/);
  const isTurnOff = /(طفي|اطفي|اطفاء|غلق|سد|off)/.test(norm);
  const isTurnOn = /(شغل|افتح|نور|علق|on)/.test(norm);

  if (tempMatch && (deviceType === 'ac' || /(درجه|حراره)/.test(norm))) {
    return {
      intent: 'set_temperature',
      device_type: 'ac',
      room: matchedRoom?.name_en || null,
      room_id: matchedRoom?.id || null,
      temperature: Number(tempMatch[1]),
      requires_confirmation: false,
    };
  }

  if (/(برد|cool)/.test(norm) && deviceType === 'ac' && !isTurnOff) {
    return {
      intent: 'set_temperature',
      device_type: 'ac',
      room: matchedRoom?.name_en || null,
      room_id: matchedRoom?.id || null,
      temperature: 22,
      mode: 'cool',
      requires_confirmation: false,
    };
  }

  if (pctMatch && (deviceType === 'light' || (!deviceType && contextMemory?.last_device_id))) {
    const lastDev = devices.find((d) => d.id === contextMemory?.last_device_id);
    if (deviceType === 'light' || lastDev?.type_code === 'light') {
      return {
        intent: 'set_brightness',
        device_id: !deviceType ? contextMemory.last_device_id : undefined,
        device_type: 'light',
        room: matchedRoom?.name_en || null,
        room_id: matchedRoom?.id || null,
        brightness: Number(pctMatch[1]),
        requires_confirmation: false,
      };
    }
  }

  // Pronoun follow-up for ON/OFF ("طفيها" / "شغلها") using last_device_id
  if (!deviceType && !matchedRoom && contextMemory?.last_device_id && (isTurnOn || isTurnOff)) {
    if (/(ها|ه)\b/.test(norm) && !/(الجهاز)/.test(norm)) {
      return {
        intent: isTurnOff ? 'turn_off' : 'turn_on',
        device_id: contextMemory.last_device_id,
        requires_confirmation: false,
      };
    }
  }

  // Generic ambiguous command ("شغل الجهاز")
  if (!deviceType && !matchedRoom && /(الجهاز|device)/.test(norm) && (isTurnOn || isTurnOff)) {
    return { intent: 'clarify_device', requires_confirmation: false };
  }

  // "طفي كل الكلوبات"
  if (/(كل|جميع)/.test(norm) && deviceType === 'light' && isTurnOff) {
    return {
      intent: 'turn_off_type',
      device_type: 'light',
      requires_confirmation: false,
    };
  }

  if (deviceType && (isTurnOn || isTurnOff)) {
    return {
      intent: isTurnOff ? 'turn_off' : 'turn_on',
      device_type: deviceType,
      room: matchedRoom?.name_en || null,
      room_id: matchedRoom?.id || null,
      requires_confirmation: false,
    };
  }

  // Direct device name match
  for (const d of devices) {
    if (
      norm.includes(normalizeArabic(d.name_ar)) ||
      norm.includes(normalizeArabic(d.name_en))
    ) {
      return {
        intent: isTurnOff ? 'turn_off' : 'turn_on',
        device_id: d.id,
        device_type: d.type_code,
        room_id: d.room_id,
        requires_confirmation: false,
      };
    }
  }

  return { intent: 'unknown', requires_confirmation: false };
}
