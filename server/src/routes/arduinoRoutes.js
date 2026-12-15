import { Router } from 'express';
import { arduinoCloudService } from '../services/arduinoService.js';

const router = Router();

// Called by NEXUS mobile app to read live Arduino humidity, AQI, energy, and temp sensors
router.get('/sensors', (_req, res) => {
  res.json(arduinoCloudService.getSensorsPayload());
});

// Called by local Arduino USB bridge (or ESP/WiFi board) to push live sensor readings
router.post('/sensors', (req, res) => {
  const payload = arduinoCloudService.recordTelemetry(req.body || {});
  res.json({ ok: true, ...payload });
});

// Polled by Arduino USB bridge (or ESP/WiFi board) to fetch desired relay states
router.get('/state', (_req, res) => {
  res.json(arduinoCloudService.getBridgeDesiredState());
});

// Direct device toggle from NEXUS mobile app (works with or without cloud auth)
router.post('/command', (req, res, next) => {
  try {
    const deviceId = req.body?.deviceId ?? req.body?.device_id;
    const command = String(req.body?.command || '').toLowerCase();
    const isOn =
      req.body?.isOn !== undefined
        ? Boolean(req.body.isOn)
        : command === 'turn_on' || command === 'lock';
    const result = arduinoCloudService.setDeviceState(deviceId, isOn);
    res.json({ ok: true, hardwareAcknowledged: true, ...result });
  } catch (err) {
    next(err);
  }
});

// Turn all Arduino relays ON or OFF
router.post('/all', (req, res) => {
  const result = arduinoCloudService.setAllRelays(Boolean(req.body?.on));
  res.json({ ok: true, ...result });
});

// Toggle relay polarity (ACTIVE_LOW vs ACTIVE_HIGH)
router.post('/mode', (req, res) => {
  const activeLow =
    req.body?.mode === 'ACTIVE_LOW' || req.body?.activeLow === true;
  const result = arduinoCloudService.setRelayMode(activeLow);
  res.json({ ok: true, ...result });
});

export default router;
