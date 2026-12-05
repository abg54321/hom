import { Router } from 'express';
import { requireAuth } from '../middleware/authMiddleware.js';
import {
  createAutomation,
  executeBackendScene,
  listAutomations,
} from '../services/automationService.js';

const router = Router();
router.use(requireAuth);

router.get('/', async (req, res, next) => {
  try {
    res.json({ automations: await listAutomations(req.user.id) });
  } catch (err) {
    next(err);
  }
});

router.post('/', async (req, res, next) => {
  try {
    const rule = await createAutomation(req.user.id, req.body || {});
    res.status(201).json({ automation: rule });
  } catch (err) {
    next(err);
  }
});

router.post('/scene', async (req, res, next) => {
  try {
    const scene = req.body?.scene;
    if (!['sleep', 'away', 'energy_saving'].includes(scene)) {
      return res.status(400).json({ error: 'scene must be sleep, away, or energy_saving' });
    }
    const result = await executeBackendScene(req.user.id, scene);
    res.json(result);
  } catch (err) {
    next(err);
  }
});

export default router;
