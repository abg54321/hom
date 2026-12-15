import http from 'node:http';
import os from 'node:os';
import { SerialPort } from 'serialport';
import { ReadlineParser } from '@serialport/parser-readline';

const PORT = Number(process.env.PORT || 3001);
let activeComPort = process.env.ARDUINO_PORT || 'COM3';
const BAUD_RATE = Number(process.env.ARDUINO_BAUD || 115200);
const CLOUD_URL = (process.env.CLOUD_URL || 'https://hom-v885.onrender.com').replace(/\/+$/, '');
let lastCloudVersion = 0;

async function detectArduinoPort() {
  if (process.env.ARDUINO_PORT) return process.env.ARDUINO_PORT;
  try {
    const ports = await SerialPort.list();
    const match = ports.find((p) => {
      const vid = String(p.vendorId || '').toLowerCase();
      const name = String(p.friendlyName || p.manufacturer || '').toLowerCase();
      return (
        vid === '2341' || // Official Arduino
        vid === '1a86' || // CH340 clone
        vid === '10c4' || // CP210x
        vid === '0403' || // FTDI
        name.includes('arduino') ||
        name.includes('usb serial')
      );
    });
    if (match?.path) return match.path;
  } catch {}
  return activeComPort;
}

const DEVICES = [
  { id: 'dev_living_light', nameAr: 'إضاءة غرفة المعيشة', nameEn: 'Living Room Light', pin: 2, note: 'D2 + LED (D13)', isOn: false },
  { id: 'dev_bedroom_light', nameAr: 'إضاءة غرفة النوم', nameEn: 'Bedroom Light', pin: 3, note: 'D3', isOn: false },
  { id: 'dev_kitchen_light', nameAr: 'إضاءة المطبخ', nameEn: 'Kitchen Light', pin: 4, note: 'D4', isOn: false },
  { id: 'dev_terrace_light', nameAr: 'كلوبات الطارمة', nameEn: 'Terrace Lights', pin: 5, note: 'D5', isOn: false },
  { id: 'dev_living_plug', nameAr: 'مقبس التلفاز الذكي', nameEn: 'Smart TV Plug', pin: 6, note: 'D6', isOn: false },
  { id: 'dev_kitchen_plug', nameAr: 'مقبس القهوة الذكي', nameEn: 'Coffee Maker Plug', pin: 7, note: 'D7', isOn: false },
  { id: 'dev_living_ac', nameAr: 'مكيف غرفة المعيشة', nameEn: 'Living Room AC', pin: 8, note: 'D8', isOn: false },
  { id: 'dev_bedroom_ac', nameAr: 'مكيف غرفة النوم', nameEn: 'Bedroom AC', pin: 9, note: 'D9', isOn: false },
];

let serial = null;
let parser = null;
let arduinoReady = false;
let activeLow = false;
let lastLine = '';
let lastSensors = {
  board: 'Arduino Uno R3',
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
let lastSensorFetchMs = 0;

// Serialize all COM port commands so sensor polls and relay toggles never collide
let serialChain = Promise.resolve();
const pendingWaiters = [];

function getLocalLanIp() {
  const ifaces = os.networkInterfaces();
  for (const [name, addrs] of Object.entries(ifaces)) {
    if (/loopback|vethernet|wsl/i.test(name)) continue;
    for (const addr of addrs || []) {
      if (addr.family === 'IPv4' && !addr.internal && !addr.address.startsWith('169.254.')) {
        return addr.address;
      }
    }
  }
  return '127.0.0.1';
}

function sendSerialCommandRaw(cmd, timeoutMs = 3000) {
  return new Promise((resolve, reject) => {
    if (!serial || !serial.isOpen) {
      return reject(new Error(`Serial port ${activeComPort} is not open`));
    }
    let nudge = null;
    const cleanup = () => {
      clearTimeout(timer);
      if (nudge) clearInterval(nudge);
    };

    const timer = setTimeout(() => {
      cleanup();
      const idx = pendingWaiters.indexOf(waiter);
      if (idx >= 0) pendingWaiters.splice(idx, 1);
      reject(new Error(`Arduino response timeout for: ${cmd}`));
    }, timeoutMs);

    const waiter = {
      resolve: (line) => {
        cleanup();
        resolve(line);
      },
    };
    pendingWaiters.push(waiter);

    serial.write(`${cmd}\n`, (err) => {
      if (err) {
        cleanup();
        const idx = pendingWaiters.indexOf(waiter);
        if (idx >= 0) pendingWaiters.splice(idx, 1);
        reject(err);
        return;
      }
      nudge = setInterval(() => {
        if (serial && serial.isOpen) {
          serial.write('\n');
        }
      }, 35);
    });
  });
}

function sendSerialCommand(cmd, timeoutMs = 3000) {
  const next = serialChain.then(() => sendSerialCommandRaw(cmd, timeoutMs));
  serialChain = next.catch(() => {});
  return next;
}

async function fetchLiveSensors({ force = false } = {}) {
  const now = Date.now();
  if (!force && lastSensors.updatedAt && now - lastSensorFetchMs < 1500) {
    return lastSensors;
  }
  if (!arduinoReady) return lastSensors;
  try {
    const line = await sendSerialCommand('SENSORS', 2500);
    if (line.startsWith('SENSORS ')) {
      const parsed = JSON.parse(line.slice(8));
      lastSensors = {
        ...lastSensors,
        ...parsed,
        updatedAt: new Date().toISOString(),
      };
      lastSensorFetchMs = Date.now();
    }
  } catch (err) {
    console.warn(`[Arduino] SENSORS read warning: ${err.message}`);
  }
  return lastSensors;
}

async function connectArduino() {
  activeComPort = await detectArduinoPort();
  console.log(`[Arduino] Opening ${activeComPort} @ ${BAUD_RATE} baud...`);
  serial = new SerialPort({ path: activeComPort, baudRate: BAUD_RATE, autoOpen: false });
  parser = serial.pipe(new ReadlineParser({ delimiter: '\n' }));

  parser.on('data', (raw) => {
    const line = String(raw).trim();
    if (!line) return;
    lastLine = line;
    if (!line.startsWith('SENSORS ')) {
      console.log(`[Uno RX] ${line}`);
    }

    if (line.startsWith('READY ') || line.startsWith('PONG ')) {
      arduinoReady = true;
    }

    if (line.startsWith('STATUS ')) {
      try {
        const parsed = JSON.parse(line.slice(7));
        activeLow = Boolean(parsed.activeLow);
        if (Array.isArray(parsed.devices)) {
          for (const d of parsed.devices) {
            const local = DEVICES.find((x) => x.id === d.id);
            if (local) local.isOn = Boolean(d.isOn);
          }
        }
      } catch {}
    }

    if (pendingWaiters.length > 0 && !line.startsWith('READY ')) {
      const waiter = pendingWaiters.shift();
      waiter.resolve(line);
    }
  });

  serial.on('open', () => {
    console.log(`[Arduino] Serial port ${activeComPort} opened (waiting for Uno reset)...`);
    setTimeout(async () => {
      try {
        const pong = await sendSerialCommand('PING', 3000);
        if (pong.startsWith('PONG')) {
          arduinoReady = true;
          console.log(`[Arduino] Connected & verified: ${pong}`);
          await sendSerialCommand('STATUS', 2500);
          await fetchLiveSensors({ force: true });
        }
      } catch (err) {
        console.warn(`[Arduino] Initial PING warning: ${err.message}`);
      }
    }, 2400);
  });

  serial.on('error', (err) => {
    arduinoReady = false;
    console.error(`[Arduino] Serial error: ${err.message}`);
  });

  serial.on('close', () => {
    arduinoReady = false;
    console.warn(`[Arduino] Port ${activeComPort} closed. Retrying in 3s...`);
    setTimeout(connectArduino, 3000);
  });

  serial.open((err) => {
    if (err) {
      console.error(`[Arduino] Failed to open ${activeComPort}: ${err.message}. Retrying in 3s...`);
      setTimeout(connectArduino, 3000);
    }
  });
}

function sendJson(res, status, data) {
  const body = JSON.stringify(data);
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization',
    'Content-Length': Buffer.byteLength(body),
  });
  res.end(body);
}

function readJsonBody(req) {
  return new Promise((resolve) => {
    let raw = '';
    req.on('data', (chunk) => {
      raw += chunk;
      if (raw.length > 65536) req.destroy();
    });
    req.on('end', () => {
      try {
        resolve(raw ? JSON.parse(raw) : {});
      } catch {
        resolve({});
      }
    });
  });
}

function renderControlPage(lanIp, sensors) {
  const cards = DEVICES.map(
    (d) => `
    <div class="card">
      <div class="title">${d.nameAr}</div>
      <div class="sub">${d.nameEn} • ${d.note}</div>
      <button class="btn ${d.isOn ? 'on' : 'off'}" onclick="toggleDev('${d.id}', ${!d.isOn})">
        ${d.isOn ? 'ON / شغال' : 'OFF / مطفي'}
      </button>
    </div>`
  ).join('');

  return `<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1">
  <title>NEXUS Smart Home • Arduino UNO</title>
  <style>
    body{font-family:system-ui,sans-serif;background:#0b1220;color:#f1f5f9;margin:0;padding:18px}
    .hdr{display:flex;flex-wrap:wrap;justify-content:space-between;align-items:center;gap:10px;margin-bottom:14px}
    h1{margin:0;font-size:21px;color:#22d3ee}
    .badge{padding:6px 12px;border-radius:999px;font-size:12px;font-weight:700;background:${arduinoReady ? '#064e3b' : '#7f1d1d'};color:${arduinoReady ? '#34d399' : '#fca5a5'}}
    .sensors{display:grid;grid-template-columns:repeat(auto-fit,minmax(145px,1fr));gap:10px;margin-bottom:14px}
    .sCard{background:#121d31;border:1px solid #1e3a5f;border-radius:14px;padding:12px;text-align:center}
    .sVal{font-size:22px;font-weight:800;color:#22d3ee;margin-top:4px}
    .sLbl{font-size:12px;color:#94a3b8}
    .info{background:#162033;border:1px solid #26354f;border-radius:12px;padding:10px 14px;font-size:13px;color:#cbd5e1;margin-bottom:14px;line-height:1.7}
    .grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(180px,1fr));gap:12px}
    .card{background:#162033;border:1px solid #26354f;border-radius:14px;padding:14px;text-align:center}
    .title{font-weight:700;font-size:15px}
    .sub{font-size:12px;color:#94a3b8;margin:6px 0 12px}
    .btn{width:100%;padding:10px;border:0;border-radius:10px;font-weight:700;cursor:pointer;font-size:14px}
    .on{background:#22d3ee;color:#082f49}.off{background:#334155;color:#e2e8f0}
    .actions{display:flex;gap:10px;margin-bottom:14px;flex-wrap:wrap}
    .act{padding:8px 14px;border-radius:10px;border:1px solid #334155;background:#1e293b;color:#f1f5f9;cursor:pointer;font-weight:600}
  </style>
</head>
<body>
  <div class="hdr">
    <h1>NEXUS Smart Home ↔ Arduino Uno (${activeComPort})</h1>
    <span class="badge">${arduinoReady ? 'متصل بالأردوينو ●' : 'بانتظار الأردوينو ○'}</span>
  </div>
  <div class="sensors">
    <div class="sCard"><div class="sLbl">درجة الحرارة (D10)</div><div class="sVal">${Number(sensors.temp).toFixed(1)} °C</div></div>
    <div class="sCard"><div class="sLbl">الرطوبة (D10)</div><div class="sVal">${Number(sensors.humidity).toFixed(0)} %</div></div>
    <div class="sCard"><div class="sLbl">جودة الهواء (A0)</div><div class="sVal">${sensors.aqi} AQI</div></div>
    <div class="sCard"><div class="sLbl">الطاقة (A1)</div><div class="sVal">${Number(sensors.powerWatts).toFixed(0)} W</div></div>
  </div>
  <div class="info">
    رابط تطبيق الموبايل (Backend URL): <b>http://${lanIp}:${PORT}</b><br>
    وضع الريليه: <b>${activeLow ? 'Active-LOW (ريليه أزرق)' : 'Active-HIGH (LED / عادي)'}</b> • حساسات: D10 (DHT11) • A0 (MQ-135) • A1 (ACS712)
  </div>
  <div class="actions">
    <button class="act" onclick="allDev(1)">تشغيل الكل</button>
    <button class="act" onclick="allDev(0)">إطفاء الكل</button>
    <button class="act" onclick="switchMode('${activeLow ? 'ACTIVE_HIGH' : 'ACTIVE_LOW'}')">
      تبديل وضع الريليه إلى ${activeLow ? 'ACTIVE_HIGH' : 'ACTIVE_LOW'}
    </button>
    <button class="act" onclick="location.reload()">تحديث الحساسات</button>
  </div>
  <div class="grid">${cards}</div>
  <script>
    async function toggleDev(id, on){
      await fetch('/api/devices/' + id + '/command', {
        method:'POST',
        headers:{'Content-Type':'application/json'},
        body: JSON.stringify({command: on ? 'turn_on' : 'turn_off', params:{}})
      });
      location.reload();
    }
    async function allDev(val){
      await fetch('/api/arduino/all', {
        method:'POST',
        headers:{'Content-Type':'application/json'},
        body: JSON.stringify({on: val === 1})
      });
      location.reload();
    }
    async function switchMode(mode){
      await fetch('/api/arduino/mode', {
        method:'POST',
        headers:{'Content-Type':'application/json'},
        body: JSON.stringify({mode})
      });
      location.reload();
    }
  </script>
</body>
</html>`;
}

const server = http.createServer(async (req, res) => {
  const urlObj = new URL(req.url || '/', `http://${req.headers.host || 'localhost'}`);
  const path = urlObj.pathname;
  const method = req.method || 'GET';

  if (method === 'OPTIONS') {
    res.writeHead(204, {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type, Authorization',
    });
    res.end();
    return;
  }

  if (method === 'GET' && path === '/') {
    const sensors = await fetchLiveSensors();
    const html = renderControlPage(getLocalLanIp(), sensors);
    res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
    res.end(html);
    return;
  }

  if (method === 'GET' && path === '/api/health') {
    return sendJson(res, 200, {
      status: 'ok',
      database: { connected: true, mode: `arduino_uno_${activeComPort.toLowerCase()}` },
      aiProvider: 'arduino_usb_bridge',
      arduinoConnected: arduinoReady,
      port: activeComPort,
    });
  }

  if (method === 'GET' && path === '/api/arduino/sensors') {
    const force = urlObj.searchParams.get('fresh') === '1';
    const sensors = await fetchLiveSensors({ force });
    return sendJson(res, 200, {
      connected: arduinoReady,
      port: activeComPort,
      activeLow,
      ...sensors,
      devices: DEVICES,
    });
  }

  if (method === 'GET' && path === '/api/system/status') {
    const sensors = await fetchLiveSensors();
    return sendJson(res, 200, {
      status: 'ok',
      arduinoConnected: arduinoReady,
      port: activeComPort,
      activeLow,
      lastLine,
      sensors,
      devices: DEVICES,
    });
  }

  if (method === 'POST' && (path === '/api/auth/login' || path === '/api/auth/register')) {
    const body = await readJsonBody(req);
    return sendJson(res, 200, {
      user: {
        id: 'usr_arduino',
        name: body.name || 'NEXUS Arduino',
        email: body.email || 'arduino@nexus.local',
      },
      accessToken: 'nexus_arduino_local_token',
      refreshToken: 'nexus_arduino_local_refresh',
    });
  }

  if (method === 'POST' && path === '/api/auth/refresh') {
    return sendJson(res, 200, {
      accessToken: 'nexus_arduino_local_token',
      refreshToken: 'nexus_arduino_local_refresh',
    });
  }

  if (method === 'POST' && path === '/api/auth/logout') {
    return sendJson(res, 200, { ok: true });
  }

  if (method === 'GET' && path === '/api/auth/profile') {
    return sendJson(res, 200, {
      user: { id: 'usr_arduino', name: 'NEXUS Arduino', email: 'arduino@nexus.local' },
    });
  }

  if (method === 'GET' && path === '/api/dashboard/summary') {
    const sensors = await fetchLiveSensors();
    const active = DEVICES.filter((d) => d.isOn).length;
    const dailyKwh = Number((((sensors.powerWatts || 12) / 1000) * 6).toFixed(2));
    return sendJson(res, 200, {
      devices: {
        realConnected: arduinoReady ? DEVICES.length : 0,
        active,
        offline: arduinoReady ? 0 : DEVICES.length,
      },
      energy: { dailyKwh, monthlyKwh: Number((dailyKwh * 30).toFixed(1)) },
      sensors,
      updatedAt: new Date().toISOString(),
    });
  }

  if (method === 'GET' && path === '/api/devices') {
    return sendJson(res, 200, { devices: DEVICES });
  }

  const cmdMatch = path.match(/^\/api\/devices\/([^/]+)\/command$/);
  if (method === 'POST' && cmdMatch) {
    const deviceId = decodeURIComponent(cmdMatch[1]);
    const body = await readJsonBody(req);
    const cmd = String(body.command || '').toLowerCase();
    const dev = DEVICES.find((d) => d.id === deviceId);

    let nextOn = false;
    if (cmd === 'turn_on' || cmd === 'lock') nextOn = true;
    else if (cmd === 'turn_off' || cmd === 'unlock') nextOn = false;
    else if (cmd === 'toggle' && dev) nextOn = !dev.isOn;

    try {
      const ack = await sendSerialCommand(`SET ${deviceId} ${nextOn ? 1 : 0}`);
      if (dev) dev.isOn = nextOn;
      lastSensorFetchMs = 0; // force fresh wattage on next sensor read
      console.log(`[HTTP->Uno] ${deviceId} -> ${nextOn ? 'ON' : 'OFF'} (${ack})`);
      return sendJson(res, 200, {
        ok: true,
        deviceId,
        pin: dev?.pin ?? null,
        isOn: nextOn,
        hardwareAcknowledged: true,
        arduinoReply: ack,
      });
    } catch (err) {
      console.error(`[HTTP->Uno] Error for ${deviceId}: ${err.message}`);
      return sendJson(res, 503, {
        ok: false,
        error: err.message,
        hardwareAcknowledged: false,
      });
    }
  }

  if (method === 'POST' && path === '/api/arduino/command') {
    const body = await readJsonBody(req);
    const deviceId = String(body.deviceId || body.device_id || '').trim();
    const cmd = String(body.command || '').toLowerCase();
    const dev = DEVICES.find((d) => d.id === deviceId);
    const nextOn =
      body.isOn !== undefined
        ? Boolean(body.isOn)
        : cmd === 'turn_on' || cmd === 'lock';

    try {
      const ack = await sendSerialCommand(`SET ${deviceId} ${nextOn ? 1 : 0}`);
      if (dev) dev.isOn = nextOn;
      lastSensorFetchMs = 0;
      console.log(`[HTTP->Uno] ${deviceId} -> ${nextOn ? 'ON' : 'OFF'} (${ack})`);
      return sendJson(res, 200, {
        ok: true,
        deviceId,
        pin: dev?.pin ?? null,
        isOn: nextOn,
        hardwareAcknowledged: true,
        arduinoReply: ack,
      });
    } catch (err) {
      return sendJson(res, 503, {
        ok: false,
        error: err.message,
        hardwareAcknowledged: false,
      });
    }
  }

  if (method === 'POST' && path === '/api/arduino/all') {
    const body = await readJsonBody(req);
    const on = Boolean(body.on);
    try {
      const ack = await sendSerialCommand(`ALL ${on ? 1 : 0}`);
      for (const d of DEVICES) d.isOn = on;
      lastSensorFetchMs = 0;
      return sendJson(res, 200, { ok: true, on, arduinoReply: ack });
    } catch (err) {
      return sendJson(res, 503, { ok: false, error: err.message });
    }
  }

  if (method === 'POST' && path === '/api/arduino/mode') {
    const body = await readJsonBody(req);
    const mode = body.mode === 'ACTIVE_LOW' ? 'ACTIVE_LOW' : 'ACTIVE_HIGH';
    try {
      const ack = await sendSerialCommand(`MODE ${mode}`);
      activeLow = mode === 'ACTIVE_LOW';
      return sendJson(res, 200, { ok: true, activeLow, arduinoReply: ack });
    } catch (err) {
      return sendJson(res, 503, { ok: false, error: err.message });
    }
  }

  if (path.startsWith('/api/')) {
    return sendJson(res, 200, { ok: true });
  }

  sendJson(res, 404, { error: 'Not found' });
});

async function syncWithCloud() {
  if (!CLOUD_URL || !arduinoReady) return;
  try {
    // 1. Pull desired relay states from hosted Render backend
    const stateRes = await fetch(`${CLOUD_URL}/api/arduino/state`, {
      signal: AbortSignal.timeout(4000),
    });
    if (stateRes.ok) {
      const data = await stateRes.json();
      if (data.version && data.version !== lastCloudVersion) {
        if (typeof data.activeLow === 'boolean' && data.activeLow !== activeLow) {
          await sendSerialCommand(`MODE ${data.activeLow ? 'ACTIVE_LOW' : 'ACTIVE_HIGH'}`);
          activeLow = data.activeLow;
        }
        if (data.relays && typeof data.relays === 'object') {
          for (const d of DEVICES) {
            if (d.id in data.relays) {
              const desired = Boolean(data.relays[d.id]);
              if (desired !== d.isOn) {
                const ack = await sendSerialCommand(`SET ${d.id} ${desired ? 1 : 0}`);
                d.isOn = desired;
                lastSensorFetchMs = 0;
                console.log(`[Cloud->Uno] ${d.id} -> ${desired ? 'ON' : 'OFF'} (${ack})`);
              }
            }
          }
        }
        lastCloudVersion = data.version;
      }
    }

    // 2. Push live Arduino sensors up to hosted Render backend
    const sensors = await fetchLiveSensors();
    await fetch(`${CLOUD_URL}/api/arduino/sensors`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        board: sensors.board || 'Arduino Uno R3',
        port: activeComPort,
        activeLow,
        ...sensors,
      }),
      signal: AbortSignal.timeout(4000),
    });
  } catch {
    // Cloud sync retries quietly on next interval if Render is cold-starting or offline
  }
}

connectArduino();
setInterval(syncWithCloud, 2000);

server.listen(PORT, '0.0.0.0', () => {
  const ip = getLocalLanIp();
  console.log('======================================================');
  console.log(`NEXUS Arduino Uno Bridge (Relays + Sensors + Cloud) running on:`);
  console.log(`  Local PC   : http://localhost:${PORT}`);
  console.log(`  Phone Wi-Fi: http://${ip}:${PORT}`);
  console.log(`  Cloud Sync : ${CLOUD_URL}`);
  console.log(`  Serial Port: ${activeComPort} (auto-detect) @ ${BAUD_RATE} baud`);
  console.log('======================================================');
});
