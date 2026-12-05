export const ALLOWED_TOOLS = [
  'get_home_status',
  'get_room_devices',
  'get_sensor_readings',
  'control_device',
  'activate_scene',
  'get_energy_report',
  'create_automation',
  'get_activity_logs',
];

export const openRouterTools = [
  {
    type: 'function',
    function: {
      name: 'get_home_status',
      description: 'Get overall home status, rooms, devices, sensors, and power usage.',
      parameters: { type: 'object', properties: {} },
    },
  },
  {
    type: 'function',
    function: {
      name: 'get_room_devices',
      description: 'List all devices in a specific room.',
      parameters: {
        type: 'object',
        properties: { room_id: { type: 'string' } },
        required: ['room_id'],
      },
    },
  },
  {
    type: 'function',
    function: {
      name: 'get_sensor_readings',
      description: 'Get latest sensor readings (temp, humidity, AQI, energy, motion).',
      parameters: { type: 'object', properties: {} },
    },
  },
  {
    type: 'function',
    function: {
      name: 'control_device',
      description: 'Control a smart home device.',
      parameters: {
        type: 'object',
        properties: {
          device_id: { type: 'string' },
          action: {
            type: 'string',
            enum: ['turn_on', 'turn_off', 'set_brightness', 'set_ac_temp', 'lock', 'unlock'],
          },
          parameters: { type: 'object' },
        },
        required: ['device_id', 'action'],
      },
    },
  },
  {
    type: 'function',
    function: {
      name: 'activate_scene',
      description: 'Activate a predefined or custom smart home scene.',
      parameters: {
        type: 'object',
        properties: { scene_id: { type: 'string' } },
        required: ['scene_id'],
      },
    },
  },
  {
    type: 'function',
    function: {
      name: 'get_energy_report',
      description: 'Get energy consumption report for a period.',
      parameters: {
        type: 'object',
        properties: { period: { type: 'string', enum: ['daily', 'weekly', 'monthly'] } },
      },
    },
  },
  {
    type: 'function',
    function: {
      name: 'create_automation',
      description: 'Create an IF-THIS-THEN-THAT automation rule.',
      parameters: {
        type: 'object',
        properties: {
          name_ar: { type: 'string' },
          name_en: { type: 'string' },
          condition_type: { type: 'string' },
          condition_value: { type: 'string' },
          action_type: { type: 'string' },
          target_id: { type: 'string' },
        },
        required: ['condition_type', 'condition_value', 'action_type', 'target_id'],
      },
    },
  },
  {
    type: 'function',
    function: {
      name: 'get_activity_logs',
      description: 'Get recent activity logs.',
      parameters: {
        type: 'object',
        properties: { limit: { type: 'number' } },
      },
    },
  },
];
