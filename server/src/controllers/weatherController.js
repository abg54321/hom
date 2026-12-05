import { getCurrentWeather, getWeatherForecast } from '../services/weatherService.js';

export async function currentWeather(req, res, next) {
  try {
    const data = await getCurrentWeather({
      lat: req.query.lat,
      lon: req.query.lon,
      city: req.query.city,
    });
    res.json(data);
  } catch (err) {
    next(err);
  }
}

export async function forecastWeather(req, res, next) {
  try {
    const data = await getWeatherForecast({
      lat: req.query.lat,
      lon: req.query.lon,
      city: req.query.city,
    });
    res.json(data);
  } catch (err) {
    next(err);
  }
}
