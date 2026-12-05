import { Router } from 'express';
import {
  getVerificationStatus,
  postCompletePairing,
  postInitiatePairing,
  postRotateSecret,
  postUnbindDevice,
  postVerifyDevice,
} from '../controllers/hardwareController.js';
import { requireAuth } from '../middleware/authMiddleware.js';

const router = Router();

router.post('/pair/initiate', requireAuth, postInitiatePairing);
router.post('/pair/complete', postCompletePairing);
router.post('/verify', postVerifyDevice);
router.post('/:deviceId/rotate-secret', requireAuth, postRotateSecret);
router.post('/:deviceId/unbind', requireAuth, postUnbindDevice);
router.get('/:deviceId/status', requireAuth, getVerificationStatus);

export default router;
