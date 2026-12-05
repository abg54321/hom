import { Router } from 'express';
import { currentWeather, forecastWeather } from '../controllers/weatherController.js';

const router = Router();

router.get('/current', currentWeather);
router.get('/forecast', forecastWeather);

export default router;
