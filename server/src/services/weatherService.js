const weatherCache = new Map();
const CACHE_TTL_MS = 10 * 60 * 1000; // 10 minutes

function mapWeatherCode(code) {
  if (code >= 95) return { condition: 'stormy', labelAr: 'عاصف', labelEn: 'Stormy' };
  if (code >= 51) return { condition: 'rainy', labelAr: 'ممطر', labelEn: 'Rainy' };
  if (code >= 2) return { condition: 'cloudy', labelAr: 'غائم', labelEn: 'Cloudy' };
  return { condition: 'sunny', labelAr: 'مشمس', labelEn: 'Sunny' };
}

async function resolveCoordinates({ lat, lon, city }) {
  if (lat !== undefined && lon !== undefined) {
    const parsedLat = Number(lat);
    const parsedLon = Number(lon);
    if (
      Number.isNaN(parsedLat) ||
      Number.isNaN(parsedLon) ||
      parsedLat < -90 ||
      parsedLat > 90 ||
      parsedLon < -180 ||
      parsedLon > 180
    ) {
      const err = new Error('Invalid latitude or longitude');
      err.statusCode = 400;
      throw err;
    }
    return { lat: parsedLat, lon: parsedLon, cityName: city || null };
  }

  if (city && String(city).trim().length > 0) {
    const geoUrl = `https://geocoding-api.open-meteo.com/v1/search?name=${encodeURIComponent(
      String(city).trim()
    )}&count=1&language=en&format=json`;
    const geoRes = await fetch(geoUrl, { signal: AbortSignal.timeout(6000) });
    if (!geoRes.ok) {
      const err = new Error('Failed to geocode city name');
      err.statusCode = 502;
      throw err;
    }
    const geoJson = await geoRes.json();
    const first = geoJson.results?.[0];
    if (!first) {
      const err = new Error(`City not found: ${city}`);
      err.statusCode = 404;
      throw err;
    }
    return {
      lat: first.latitude,
      lon: first.longitude,
      cityName: first.name,
    };
  }

  const err = new Error('Either (lat, lon) or city is required');
  err.statusCode = 400;
  throw err;
}

export async function getCurrentWeather({ lat, lon, city }) {
  const resolved = await resolveCoordinates({ lat, lon, city });
  const cacheKey = `cur:${resolved.lat.toFixed(2)},${resolved.lon.toFixed(2)}`;
  const cached = weatherCache.get(cacheKey);

  if (cached && Date.now() - cached.fetchedAtMs < CACHE_TTL_MS) {
    return { ...cached.data, cached: true, isStale: false };
  }

  try {
    const url = `https://api.open-meteo.com/v1/forecast?latitude=${resolved.lat}&longitude=${resolved.lon}&current=temperature_2m,relative_humidity_2m,wind_speed_10m,weather_code&timezone=auto`;
    const resp = await fetch(url, { signal: AbortSignal.timeout(7000) });
    if (!resp.ok) {
      throw new Error(`Open-Meteo HTTP ${resp.status}`);
    }
    const json = await resp.json();
    const cur = json.current || {};
    const mapped = mapWeatherCode(Number(cur.weather_code ?? 0));

    const payload = {
      latitude: resolved.lat,
      longitude: resolved.lon,
      city: resolved.cityName,
      temperatureC: Number(cur.temperature_2m),
      humidity: Number(cur.relative_humidity_2m),
      windSpeedKmh: Number(cur.wind_speed_10m),
      weatherCode: Number(cur.weather_code ?? 0),
      condition: mapped.condition,
      conditionLabelAr: mapped.labelAr,
      conditionLabelEn: mapped.labelEn,
      unit: 'C',
      source: 'open-meteo',
      updatedAt: new Date().toISOString(),
      cached: false,
      isStale: false,
    };

    weatherCache.set(cacheKey, { data: payload, fetchedAtMs: Date.now() });
    return payload;
  } catch (err) {
    if (cached) {
      return {
        ...cached.data,
        cached: true,
        isStale: true,
        warning: `Showing cached weather (${err.message})`,
      };
    }
    const unavailable = new Error(`Weather data unavailable: ${err.message}`);
    unavailable.statusCode = 503;
    throw unavailable;
  }
}

export async function getWeatherForecast({ lat, lon, city }) {
  const resolved = await resolveCoordinates({ lat, lon, city });
  const cacheKey = `fc:${resolved.lat.toFixed(2)},${resolved.lon.toFixed(2)}`;
  const cached = weatherCache.get(cacheKey);

  if (cached && Date.now() - cached.fetchedAtMs < CACHE_TTL_MS) {
    return { ...cached.data, cached: true, isStale: false };
  }

  try {
    const url = `https://api.open-meteo.com/v1/forecast?latitude=${resolved.lat}&longitude=${resolved.lon}&daily=weather_code,temperature_2m_max,temperature_2m_min&timezone=auto&forecast_days=5`;
    const resp = await fetch(url, { signal: AbortSignal.timeout(7000) });
    if (!resp.ok) {
      throw new Error(`Open-Meteo HTTP ${resp.status}`);
    }
    const json = await resp.json();
    const daily = json.daily || {};
    const dates = daily.time || [];
    const codes = daily.weather_code || [];
    const maxTemps = daily.temperature_2m_max || [];
    const minTemps = daily.temperature_2m_min || [];

    const days = dates.map((d, i) => ({
      date: d,
      ...mapWeatherCode(Number(codes[i] ?? 0)),
      tempMaxC: Number(maxTemps[i]),
      tempMinC: Number(minTemps[i]),
    }));

    const payload = {
      latitude: resolved.lat,
      longitude: resolved.lon,
      city: resolved.cityName,
      days,
      source: 'open-meteo',
      updatedAt: new Date().toISOString(),
      cached: false,
      isStale: false,
    };

    weatherCache.set(cacheKey, { data: payload, fetchedAtMs: Date.now() });
    return payload;
  } catch (err) {
    if (cached) {
      return {
        ...cached.data,
        cached: true,
        isStale: true,
        warning: `Showing cached forecast (${err.message})`,
      };
    }
    const unavailable = new Error(`Weather forecast unavailable: ${err.message}`);
    unavailable.statusCode = 503;
    throw unavailable;
  }
}
