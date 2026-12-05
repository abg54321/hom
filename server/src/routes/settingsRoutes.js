import { Router } from 'express';
import {
  getUserSettings,
  updateUserSettings,
} from '../controllers/settingsController.js';
import { requireAuth } from '../middleware/authMiddleware.js';

const router = Router();
router.use(requireAuth);
router.get('/', getUserSettings);
router.put('/', updateUserSettings);
export default router;
