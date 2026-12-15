const ONLINE_TIMEOUT_MS = 15_000;
const DEVICE_ID_RE = /^[a-zA-Z0-9_:-]{2,64}$/;

const DEFAULT_DEVICES = [
  { id: 'dev_living_light', nameAr: 'إضاءة غرفة المعيشة', nameEn: 'Living Room Light', pin: 2, isOn: false },
  { id: 'dev_bedroom_light', nameAr: 'إضاءة غرفة النوم', nameEn: 'Bedroom Light', pin: 3, isOn: false },
  { id: 'dev_kitchen_light', nameAr: 'إضاءة المطبخ', nameEn: 'Kitchen Light', pin: 4, isOn: false },
  { id: 'dev_terrace_light', nameAr: 'كلوبات الطارمة', nameEn: 'Terrace Lights', pin: 5, isOn: false },
  { id: 'dev_living_plug', nameAr: 'مقبس التلفاز الذكي', nameEn: 'Smart TV Plug', pin: 6, isOn: false },
  { id: 'dev_kitchen_plug', nameAr: 'مقبس القهوة الذكي', nameEn: 'Coffee Maker Plug', pin: 7, isOn: false },
  { id: 'dev_living_ac', nameAr: 'مكيف غرفة المعيشة', nameEn: 'Living Room AC', pin: 8, isOn: false },
  { id: 'dev_bedroom_ac', nameAr: 'مكيف غرفة النوم', nameEn: 'Bedroom AC', pin: 9, isOn: false },
];

class ArduinoCloudService {
  constructor() {
    this.reset();
  }

  reset() {
    this.relays = {};
    for (const d of DEFAULT_DEVICES) {
      this.relays[d.id] = d.isOn ? 1 : 0;
    }
    this.version = 1;
    this.activeLow = false;
    this.lastSeenAt = null;
    this.board = 'Arduino Uno R3';
    this.port = 'COM3';
    this.sensors = {
      temp: 24.5,
      humidity: 46.0,
      dhtConnected: false,
      aqi: 35,
      aqiRaw: 120,
      voltage: 220.0,
      current: 0.05,
      powerWatts: 12.0,
      activeRelays: 0,
      updatedAt: null,
    };
  }

  _toBit(val) {
    if (typeof val === 'boolean') return val ? 1 : 0;
    if (typeof val === 'number') return val ? 1 : 0;
    const s = String(val ?? '').trim().toLowerCase();
    return s === '1' || s === 'true' || s === 'on' || s === 'turn_on' ? 1 : 0;
  }

  setDeviceState(deviceId, isOn) {
    const id = String(deviceId || '').trim();
    if (!DEVICE_ID_RE.test(id)) {
      const err = new Error('Invalid deviceId');
      err.statusCode = 400;
      throw err;
    }
    const bit = this._toBit(isOn);
    if (this.relays[id] !== bit) {
      this.relays[id] = bit;
      this.version += 1;
    }
    return { deviceId: id, isOn: bit === 1, version: this.version };
  }

  setAllRelays(on) {
    const bit = this._toBit(on);
    for (const key of Object.keys(this.relays)) {
      this.relays[key] = bit;
    }
    this.version += 1;
    return { on: bit === 1, version: this.version, relays: { ...this.relays } };
  }

  setRelayMode(activeLow) {
    this.activeLow = Boolean(activeLow);
    this.version += 1;
    return { activeLow: this.activeLow, version: this.version };
  }

  recordTelemetry(payload = {}) {
    this.lastSeenAt = new Date().toISOString();
    if (payload.board) this.board = String(payload.board).slice(0, 64);
    if (payload.port) this.port = String(payload.port).slice(0, 32);
    if (typeof payload.activeLow === 'boolean') {
      this.activeLow = payload.activeLow;
    }

    const num = (v, fallback) => {
      const n = Number(v);
      return Number.isFinite(n) ? n : fallback;
    };

    this.sensors = {
      temp: num(payload.temp, this.sensors.temp),
      humidity: num(payload.humidity, this.sensors.humidity),
      dhtConnected: Boolean(payload.dhtConnected ?? this.sensors.dhtConnected),
      aqi: num(payload.aqi, this.sensors.aqi),
      aqiRaw: num(payload.aqiRaw, this.sensors.aqiRaw),
      voltage: num(payload.voltage, this.sensors.voltage),
      current: num(payload.current, this.sensors.current),
      powerWatts: num(payload.powerWatts, this.sensors.powerWatts),
      activeRelays: num(payload.activeRelays, this.sensors.activeRelays),
      updatedAt: this.lastSeenAt,
    };
    return this.getSensorsPayload();
  }

  getBridgeDesiredState() {
    this.lastSeenAt = new Date().toISOString();
    return {
      ok: true,
      version: this.version,
      activeLow: this.activeLow,
      relays: { ...this.relays },
    };
  }

  isConnected() {
    if (!this.lastSeenAt) return false;
    return Date.now() - new Date(this.lastSeenAt).getTime() <= ONLINE_TIMEOUT_MS;
  }

  getSensorsPayload() {
    const devices = DEFAULT_DEVICES.map((d) => ({
      ...d,
      isOn: Boolean(this.relays[d.id]),
    }));
    return {
      connected: this.isConnected(),
      board: this.board,
      port: this.port,
      activeLow: this.activeLow,
      ...this.sensors,
      version: this.version,
      devices,
    };
  }
}

export const arduinoCloudService = new ArduinoCloudService();
