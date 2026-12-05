import {
  completePairing,
  getDeviceVerificationStatus,
  initiatePairing,
  rotateDeviceSecret,
  unbindDevice,
  verifyDeviceCredentials,
} from '../services/hardwareService.js';

export async function postInitiatePairing(req, res, next) {
  try {
    const deviceId = req.body?.device_id || req.body?.deviceId;
    const ttlSeconds = req.body?.ttl_seconds ?? req.body?.ttlSeconds;
    const result = await initiatePairing(req.user.id, deviceId, {
      ttlSeconds,
      role: req.user.role,
    });
    res.status(201).json(result);
  } catch (err) {
    next(err);
  }
}

export async function postCompletePairing(req, res, next) {
  try {
    const pairingToken = req.body?.pairing_token || req.body?.pairingToken;
    const hardwareId = req.body?.hardware_id || req.body?.hardwareId;
    const deviceId = req.body?.device_id || req.body?.deviceId;
    const result = await completePairing({ pairingToken, hardwareId, deviceId });
    res.json(result);
  } catch (err) {
    next(err);
  }
}

export async function postVerifyDevice(req, res, next) {
  try {
    const deviceId = req.body?.device_id || req.body?.deviceId;
    const hardwareId = req.body?.hardware_id || req.body?.hardwareId;
    const homeId = req.body?.home_id || req.body?.homeId;
    const deviceSecret = req.body?.device_secret || req.body?.deviceSecret;
    const result = await verifyDeviceCredentials({
      deviceId,
      hardwareId,
      homeId,
      deviceSecret,
    });
    if (!result.verified) {
      return res.status(401).json(result);
    }
    res.json(result);
  } catch (err) {
    next(err);
  }
}

export async function postRotateSecret(req, res, next) {
  try {
    const result = await rotateDeviceSecret(req.user.id, req.params.deviceId, {
      role: req.user.role,
    });
    res.json(result);
  } catch (err) {
    next(err);
  }
}

export async function postUnbindDevice(req, res, next) {
  try {
    const result = await unbindDevice(req.user.id, req.params.deviceId, {
      role: req.user.role,
    });
    res.json(result);
  } catch (err) {
    next(err);
  }
}

export async function getVerificationStatus(req, res, next) {
  try {
    const result = await getDeviceVerificationStatus(req.user.id, req.params.deviceId, {
      role: req.user.role,
    });
    res.json(result);
  } catch (err) {
    next(err);
  }
}
