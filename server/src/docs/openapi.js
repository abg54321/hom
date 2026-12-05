export const openApiSpec = {
  openapi: '3.0.3',
  info: {
    title: 'NEXUS Smart Home AI — Phase 01 API',
    version: '2.0.0',
    description:
      'REST API for NEXUS Smart Home AI: Auth, PostgreSQL Devices & Readings, Open-Meteo Weather, Dashboard, Settings, and AURA AI.',
  },
  components: {
    securitySchemes: {
      bearerAuth: {
        type: 'http',
        scheme: 'bearer',
        bearerFormat: 'JWT',
      },
    },
  },
  paths: {
    '/api/health': {
      get: {
        summary: 'Server & Database Health Check',
        responses: { 200: { description: 'Server status, DB health, uptime, time, version' } },
      },
    },
    '/api/system/status': {
      get: {
        summary: 'Detailed System Components Status',
        responses: { 200: { description: 'Status of server, DB, weather, and AURA AI' } },
      },
    },
    '/api/auth/register': {
      post: {
        summary: 'Register new user & default home',
        requestBody: { required: true },
        responses: { 201: { description: 'User created with JWT tokens' }, 409: { description: 'Email exists' } },
      },
    },
    '/api/auth/login': {
      post: {
        summary: 'Login with email and password',
        responses: { 200: { description: 'JWT tokens & user' }, 401: { description: 'Invalid credentials' } },
      },
    },
    '/api/auth/refresh': {
      post: { summary: 'Refresh expired access token', responses: { 200: { description: 'New accessToken' } } },
    },
    '/api/auth/logout': {
      post: { summary: 'Revoke refresh token', responses: { 200: { description: 'Logged out' } } },
    },
    '/api/auth/profile': {
      get: { summary: 'Get authenticated user profile', security: [{ bearerAuth: [] }], responses: { 200: { description: 'User & homes' } } },
    },
    '/api/weather/current': {
      get: {
        summary: 'Get current real weather from Open-Meteo',
        parameters: [
          { name: 'lat', in: 'query', schema: { type: 'number' } },
          { name: 'lon', in: 'query', schema: { type: 'number' } },
          { name: 'city', in: 'query', schema: { type: 'string' } },
        ],
        responses: { 200: { description: 'Current temperature, humidity, wind, condition' }, 503: { description: 'Unavailable' } },
      },
    },
    '/api/weather/forecast': {
      get: {
        summary: 'Get 5-day weather forecast from Open-Meteo',
        responses: { 200: { description: '5-day forecast' } },
      },
    },
    '/api/devices': {
      get: { summary: 'List user devices', security: [{ bearerAuth: [] }], responses: { 200: { description: 'Devices list' } } },
      post: { summary: 'Create device', security: [{ bearerAuth: [] }], responses: { 201: { description: 'Device created' } } },
    },
    '/api/devices/{id}': {
      put: { summary: 'Update device', security: [{ bearerAuth: [] }], responses: { 200: { description: 'Updated device' } } },
      delete: { summary: 'Delete device', security: [{ bearerAuth: [] }], responses: { 200: { description: 'Deleted' } } },
    },
    '/api/devices/readings': {
      post: { summary: 'Record a device reading', security: [{ bearerAuth: [] }], responses: { 201: { description: 'Reading recorded' } } },
    },
    '/api/devices/{deviceId}/readings': {
      get: { summary: 'Get device readings history', security: [{ bearerAuth: [] }], responses: { 200: { description: 'Readings list' } } },
    },
    '/api/dashboard/summary': {
      get: { summary: 'Get real dashboard summary', security: [{ bearerAuth: [] }], responses: { 200: { description: 'Energy, devices & home summary' } } },
    },
    '/api/settings': {
      get: { summary: 'Get user settings & tariff', security: [{ bearerAuth: [] }], responses: { 200: { description: 'Settings' } } },
      put: { summary: 'Update user settings & tariff', security: [{ bearerAuth: [] }], responses: { 200: { description: 'Updated' } } },
    },
    '/api/ai/chat': {
      post: { summary: 'AURA AI Chat with tool calling', responses: { 200: { description: 'AI reply & tool calls' } } },
    },
  },
};
