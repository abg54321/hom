/**
 * Smart Device Simulator — realistic state & electrical physics for 6 simulated device types.
 */

export function applyDeviceCommand(device, command, params = {}) {
  const type = device.type_code;
  const state = { ...(device.state_json || {}) };
  let isOn = Boolean(device.is_on);
  let isOnline = Boolean(device.is_online);

  switch (command) {
    case 'turn_on':
      isOn = true;
      break;
    case 'turn_off':
      isOn = false;
      break;
    case 'set_brightness': {
      if (type !== 'light') throw new Error('set_brightness only applies to lights');
      const brightnessVal = Number(params.brightness ?? 80);
      if (!Number.isFinite(brightnessVal)) {
        throw new Error('brightness must be a valid number');
      }
      isOn = true;
      state.brightness = Math.min(100, Math.max(0, brightnessVal));
      break;
    }
    case 'set_temperature': {
      if (type !== 'ac') throw new Error('set_temperature only applies to air conditioners');
      const tempVal = Number(params.temperature ?? 24);
      if (!Number.isFinite(tempVal)) {
        throw new Error('temperature must be a valid number');
      }
      isOn = true;
      state.targetTemp = Math.min(30, Math.max(16, tempVal));
      break;
    }
    case 'set_mode':
      if (type !== 'ac') throw new Error('set_mode only applies to air conditioners');
      if (!['cool', 'heat', 'auto'].includes(params.mode)) {
        throw new Error('AC mode must be cool, heat, or auto');
      }
      isOn = true;
      state.mode = params.mode;
      break;
    case 'set_fan_speed':
      if (type !== 'ac' && type !== 'fan') {
        throw new Error('set_fan_speed only applies to AC or Fan');
      }
      if (!['low', 'medium', 'high', 'auto'].includes(params.speed)) {
        throw new Error('Speed must be low, medium, high, or auto');
      }
      isOn = true;
      state.fanSpeed = params.speed;
      break;
    case 'set_door_state':
      if (type !== 'door_sensor') {
        throw new Error('set_door_state only applies to door_sensor');
      }
      if (!['OPEN', 'CLOSED'].includes(params.doorState)) {
        throw new Error('doorState must be OPEN or CLOSED');
      }
      state.doorState = params.doorState;
      state.lastChangedAt = new Date().toISOString();
      isOn = params.doorState === 'OPEN';
      break;
    case 'simulate_disconnect':
      isOnline = false;
      break;
    case 'simulate_reconnect':
      isOnline = true;
      break;
    default:
      throw new Error(`Unsupported command: ${command}`);
  }

  return { isOn, isOnline, state };
}

export function computeElectricalMetrics(device, stateOverride = null, isOnOverride = null) {
  const type = device.type_code;
  const state = stateOverride || device.state_json || {};
  const isOn = isOnOverride !== null ? isOnOverride : Boolean(device.is_on);
  const isOnline = Boolean(device.is_online);

  if (!isOnline || !isOn) {
    return { watts: 0, voltage: isOnline ? 220 : 0, current: 0 };
  }

  let watts = 0;
  switch (type) {
    case 'light': {
      const b = Number(state.brightness ?? 80);
      watts = Number((4 + 20 * (b / 100)).toFixed(1));
      break;
    }
    case 'ac': {
      const mode = state.mode || 'cool';
      watts = mode === 'heat' ? 1450 : mode === 'auto' ? 850 : 1250;
      break;
    }
    case 'fan': {
      const sp = state.fanSpeed || 'medium';
      watts = sp === 'high' ? 70 : sp === 'low' ? 25 : 45;
      break;
    }
    case 'plug': {
      watts = Number(state.loadWatts ?? 110);
      break;
    }
    case 'sensor':
    case 'door_sensor':
      watts = 1.5;
      break;
    default:
      watts = 15;
  }

  const voltage = 220;
  const current = Number((watts / voltage).toFixed(2));
  return { watts, voltage, current };
}
