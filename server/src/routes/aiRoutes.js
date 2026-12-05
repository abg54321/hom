import { Router } from 'express';
import {
  handleAiExecute,
  handleAuditLogs,
  handleChat,
} from '../controllers/aiController.js';
import { requireAuth } from '../middleware/authMiddleware.js';
import { sanitizeChatInput } from '../middleware/securityMiddleware.js';

const router = Router();

router.post('/chat', sanitizeChatInput, handleChat);
router.post('/execute', requireAuth, handleAiExecute);
router.get('/audit', requireAuth, (req, res, next) => {
  if (req.user.role !== 'developer') {
    return res.status(403).json({ error: 'Developer SAADI access required' });
  }
  next();
}, handleAuditLogs);

export default router;
