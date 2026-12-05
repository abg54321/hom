import { Router } from 'express';
import { query } from '../db/database.js';
import { requireAuth } from '../middleware/authMiddleware.js';
import { sanitizeChatInput } from '../middleware/securityMiddleware.js';
import { confirmAuraAction, processAuraMessage } from '../ai/auraCoreService.js';
import {
  generateProactiveSuggestions,
  getSmartEnergyAnalytics,
  respondToSuggestion,
} from '../ai/energyAnalyticsService.js';
import { executeBackendScene } from '../services/automationService.js';
import { sendDeviceCommand } from '../services/deviceService.js';

const router = Router();
router.use(requireAuth);

router.post('/message', sanitizeChatInput, async (req, res, next) => {
  try {
    const result = await processAuraMessage(req.user.id, req.body.message);
    res.json(result);
  } catch (err) {
    next(err);
  }
});

router.post('/confirm', async (req, res, next) => {
  try {
    const result = await confirmAuraAction(req.user.id, req.body?.pendingAction);
    res.json(result);
  } catch (err) {
    next(err);
  }
});

router.get('/history', async (req, res, next) => {
  try {
    const rows = await query(
      `SELECT id, role, content, structured_intent_json, execution_status, created_at
       FROM aura_conversations
       WHERE user_id = $1
       ORDER BY id DESC
       LIMIT 50`,
      [req.user.id]
    );
    res.json({ history: rows.rows.reverse() });
  } catch (err) {
    next(err);
  }
});

router.delete('/history', async (req, res, next) => {
  try {
    await query(`DELETE FROM aura_conversations WHERE user_id = $1`, [req.user.id]);
    await query(`DELETE FROM aura_context_memory WHERE user_id = $1`, [req.user.id]);
    res.json({ ok: true });
  } catch (err) {
    next(err);
  }
});

router.get('/analytics', async (req, res, next) => {
  try {
    res.json(await getSmartEnergyAnalytics(req.user.id));
  } catch (err) {
    next(err);
  }
});

router.get('/suggestions', async (req, res, next) => {
  try {
    const suggestions = await generateProactiveSuggestions(req.user.id);
    res.json({ suggestions });
  } catch (err) {
    next(err);
  }
});

router.post('/suggestions/:id/respond', async (req, res, next) => {
  try {
    const decision = req.body?.decision;
    if (!['accept', 'reject'].includes(decision)) {
      return res.status(400).json({ error: 'decision must be accept or reject' });
    }
    const updated = await respondToSuggestion(req.user.id, req.params.id, decision);
    if (decision === 'accept' && updated.suggested_action_json) {
      const act = updated.suggested_action_json;
      if (act.scene) {
        await executeBackendScene(req.user.id, act.scene);
      } else if (act.device_id && act.command) {
        await sendDeviceCommand(req.user.id, act.device_id, act.command, act.params || {});
      }
    }
    res.json({ suggestion: updated });
  } catch (err) {
    next(err);
  }
});

export default router;
