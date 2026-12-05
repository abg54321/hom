import { Router } from 'express';
import {
  getDevices,
  getReadings,
  getRooms,
  getTypes,
  postCommand,
  postDevice,
  postReading,
  postSource,
  putDevice,
  removeDevice,
} from '../controllers/deviceController.js';
import { requireAuth } from '../middleware/authMiddleware.js';

const router = Router();

router.use(requireAuth);
router.get('/types', getTypes);
router.get('/rooms', getRooms);
router.get('/', getDevices);
router.post('/', postDevice);
router.put('/:id', putDevice);
router.delete('/:id', removeDevice);
router.post('/:id/command', postCommand);
router.post('/:id/source', postSource);
router.post('/readings', postReading);
router.get('/:deviceId/readings', getReadings);

export default router;
