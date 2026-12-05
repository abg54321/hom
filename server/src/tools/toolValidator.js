import { ALLOWED_TOOLS } from './toolDefinitions.js';

const ALLOWED_ACTIONS = new Set([
  'turn_on',
  'turn_off',
  'set_brightness',
  'set_ac_temp',
  'lock',
  'unlock',
]);

const SAFE_ID_REGEX = /^[a-zA-Z0-9_-]{2,64}$/;

export function validateToolCall(call, context = {}) {
  if (!call || typeof call.name !== 'string') {
    return { valid: false, error: 'Missing tool name' };
  }
  if (!ALLOWED_TOOLS.includes(call.name)) {
    return { valid: false, error: `Unauthorized tool: ${call.name}` };
  }

  const args = call.arguments && typeof call.arguments === 'object' ? call.arguments : {};

  if (call.name === 'control_device') {
    if (!SAFE_ID_REGEX.test(String(args.device_id || ''))) {
      return { valid: false, error: 'Invalid device_id format' };
    }
    if (!ALLOWED_ACTIONS.has(String(args.action || ''))) {
      return { valid: false, error: `Invalid device action: ${args.action}` };
    }
    if (Array.isArray(context.devices) && context.devices.length > 0) {
      const exists = context.devices.some((d) => d.id === args.device_id);
      if (!exists) {
        return { valid: false, error: `Unknown device_id: ${args.device_id}` };
      }
    }
    if (args.parameters?.targetTemp !== undefined) {
      const t = Number(args.parameters.targetTemp);
      if (Number.isNaN(t) || t < 16 || t > 32) {
        return { valid: false, error: 'AC targetTemp must be between 16 and 32' };
      }
    }
    if (args.parameters?.brightness !== undefined) {
      const b = Number(args.parameters.brightness);
      if (Number.isNaN(b) || b < 0 || b > 100) {
        return { valid: false, error: 'Brightness must be between 0 and 100' };
      }
    }
  }

  if (call.name === 'activate_scene') {
    if (!SAFE_ID_REGEX.test(String(args.scene_id || ''))) {
      return { valid: false, error: 'Invalid scene_id format' };
    }
  }

  if (call.name === 'get_room_devices') {
    if (!SAFE_ID_REGEX.test(String(args.room_id || ''))) {
      return { valid: false, error: 'Invalid room_id format' };
    }
  }

  return { valid: true, sanitized: { name: call.name, arguments: args } };
}
