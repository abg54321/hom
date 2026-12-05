export function runMockAi({ message, language = 'ar', context = {} }) {
  const text = String(message || '').trim().toLowerCase();
  const isAr = language === 'ar';
  const devices = Array.isArray(context.devices) ? context.devices : [];
  const rooms = Array.isArray(context.rooms) ? context.rooms : [];

  if (text.includes('طارمة') || text.includes('terrace')) {
    if (text.includes('مطر') || text.includes('rain')) {
      return {
        reply: isAr
          ? 'تم إنشاء قاعدة أتمتة: إذا هطل المطر سيتم إطفاء إنارة الطارمة تلقائياً.'
          : 'Automation created: Terrace lights turn OFF on rain.',
        provider: 'local_mock',
        toolCalls: [
          {
            name: 'create_automation',
            arguments: {
              name_ar: 'إطفاء إنارة الطارمة عند المطر',
              name_en: 'Turn Terrace Lights OFF on Rain',
              condition_type: 'rain_detected',
              condition_value: 'true',
              action_type: 'turn_off',
              target_id: 'dev_terrace_light',
            },
          },
        ],
      };
    }

    const turnOff = text.includes('طفي') || text.includes('طف') || text.includes('off');
    return {
      reply: isAr
        ? turnOff
          ? 'تم إطفاء كلوبات الطارمة.'
          : 'تم تشغيل كلوبات الطارمة.'
        : turnOff
        ? 'Terrace lights turned OFF.'
        : 'Terrace lights turned ON.',
      provider: 'local_mock',
      toolCalls: [
        {
          name: 'control_device',
          arguments: {
            device_id: 'dev_terrace_light',
            action: turnOff ? 'turn_off' : 'turn_on',
          },
        },
      ],
    };
  }

  if (text.includes('مطبخ') || text.includes('kitchen')) {
    const kitchenDevs = devices.filter((d) => d.roomId === 'room_kitchen');
    const calls = (kitchenDevs.length ? kitchenDevs : [{ id: 'dev_kitchen_light' }]).map(
      (d) => ({
        name: 'control_device',
        arguments: { device_id: d.id, action: 'turn_off' },
      })
    );
    return {
      reply: isAr
        ? 'تم إطفاء جميع أجهزة المطبخ.'
        : 'All kitchen devices turned OFF.',
      provider: 'local_mock',
      toolCalls: calls,
    };
  }

  if (text.includes('مكيف') || text.includes('ac')) {
    const match = text.match(/\d{2}/);
    const temp = match ? Math.min(30, Math.max(16, Number(match[0]))) : 24;
    return {
      reply: isAr
        ? `تم تشغيل المكيف وضبطه على ${temp}°C.`
        : `AC turned ON and set to ${temp}°C.`,
      provider: 'local_mock',
      toolCalls: [
        {
          name: 'control_device',
          arguments: {
            device_id: 'dev_living_ac',
            action: 'set_ac_temp',
            parameters: { targetTemp: temp },
          },
        },
      ],
    };
  }

  if (text.includes('سينما') || text.includes('cinema')) {
    return {
      reply: isAr ? 'تم تفعيل وضع السينما.' : 'Cinema mode activated.',
      provider: 'local_mock',
      toolCalls: [
        {
          name: 'activate_scene',
          arguments: { scene_id: 'scene_cinema' },
        },
      ],
    };
  }

  if (text.includes('حرارة') || text.includes('temperature')) {
    const bedroom = rooms.find((r) => r.id === 'room_bedroom') || rooms[0];
    const temp = bedroom ? bedroom.temperature : 22.0;
    return {
      reply: isAr
        ? `درجة حرارة غرفة النوم الحالية هي ${temp}°C.`
        : `Bedroom temperature is ${temp}°C.`,
      provider: 'local_mock',
      toolCalls: [{ name: 'get_home_status', arguments: {} }],
    };
  }

  if (text.includes('كهرباء') || text.includes('استهلاك') || text.includes('energy')) {
    const watts = context.totalWatts ?? 0;
    return {
      reply: isAr
        ? `الاستهلاك الحالي للمنزل هو ${Math.round(watts)} واط.`
        : `Current home power consumption is ${Math.round(watts)} W.`,
      provider: 'local_mock',
      toolCalls: [{ name: 'get_energy_report', arguments: { period: 'daily' } }],
    };
  }

  if (text.includes('مشتغل') || text.includes('active')) {
    const active = devices.filter((d) => d.isOn);
    const names = active.map((d) => (isAr ? d.nameAr : d.nameEn)).join('، ');
    return {
      reply: isAr
        ? `الأجهزة المشتغلة حالياً (${active.length}): ${names || 'لا يوجد'}`
        : `Active devices (${active.length}): ${names || 'None'}`,
      provider: 'local_mock',
      toolCalls: [{ name: 'get_home_status', arguments: {} }],
    };
  }

  return {
    reply: isAr
      ? 'أنا AURA مساعدتك الذكية. يمكنك طلب تشغيل أو إطفاء الأجهزة، تفعيل المشاهد، أو الاستعلام عن الطاقة والحرارة.'
      : 'I am AURA, your smart home AI. Ask me to control devices, activate scenes, or check energy and temperature.',
    provider: 'local_mock',
    toolCalls: [],
  };
}
