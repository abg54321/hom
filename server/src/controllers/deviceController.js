import {
  changeDeviceSource,
  createDevice,
  deleteDevice,
  getDeviceReadings,
  listDeviceTypes,
  listUserDevices,
  listUserRooms,
  recordDeviceReading,
  sendDeviceCommand,
  updateDevice,
} from '../services/deviceService.js';

export async function getTypes(_req, res, next) {
  try {
    res.json({ types: await listDeviceTypes() });
  } catch (err) {
    next(err);
  }
}

export async function getRooms(req, res, next) {
  try {
    res.json({ rooms: await listUserRooms(req.user.id) });
  } catch (err) {
    next(err);
  }
}

export async function getDevices(req, res, next) {
  try {
    res.json({ devices: await listUserDevices(req.user.id) });
  } catch (err) {
    next(err);
  }
}

export async function postDevice(req, res, next) {
  try {
    const device = await createDevice(req.user.id, req.body || {});
    res.status(201).json({ device });
  } catch (err) {
    next(err);
  }
}

export async function putDevice(req, res, next) {
  try {
    const device = await updateDevice(req.user.id, req.params.id, req.body || {});
    res.json({ device });
  } catch (err) {
    next(err);
  }
}

export async function removeDevice(req, res, next) {
  try {
    const result = await deleteDevice(req.user.id, req.params.id);
    res.json(result);
  } catch (err) {
    next(err);
  }
}

export async function postReading(req, res, next) {
  try {
    const reading = await recordDeviceReading(req.user.id, req.body || {});
    res.status(201).json({ reading });
  } catch (err) {
    next(err);
  }
}

export async function getReadings(req, res, next) {
  try {
    const readings = await getDeviceReadings(
      req.user.id,
      req.params.deviceId,
      req.query.limit
    );
    res.json({ readings });
  } catch (err) {
    next(err);
  }
}

export async function postCommand(req, res, next) {
  try {
    const { command, params } = req.body || {};
    if (!command) {
      return res.status(400).json({ error: 'command is required' });
    }
    const result = await sendDeviceCommand(
      req.user.id,
      req.params.id,
      command,
      params || {}
    );
    res.json(result);
  } catch (err) {
    next(err);
  }
}

export async function postSource(req, res, next) {
  try {
    const { source_mode } = req.body || {};
    const device = await changeDeviceSource(
      req.user.id,
      req.params.id,
      source_mode
    );
    res.json({ device });
  } catch (err) {
    next(err);
  }
}
