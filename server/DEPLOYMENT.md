# NEXUS Smart Home AI — HTTPS Production Deployment Guide

## 1. Prerequisites
- Managed or self-hosted **PostgreSQL 16** (separate production database; never run test seeds on production).
- **Mosquitto 2** with TLS (`infra/mosquitto/mosquitto-tls.conf.example`), `allow_anonymous false`, `passwd`, and `aclfile`.
- Reverse proxy / PaaS terminating **HTTPS (TLS 1.2+)** in front of Node.js port `3001`.

## 2. Required Production Environment Variables
Set these in your hosting provider's secret manager (never commit to Git):
- `NODE_ENV=production`
- `PORT=3001`
- `ENFORCE_HTTPS=true`
- `ALLOWED_ORIGIN=https://your-app-or-admin-domain`
- `DATABASE_URL=postgresql://<user>:<password>@<host>:5432/<prod_db>?sslmode=require`
- `JWT_SECRET=<64-hex-random>`
- `JWT_REFRESH_SECRET=<64-hex-random>`
- `OPENROUTER_API_KEY=<valid-openrouter-key>`
- `OPENROUTER_MODEL=openai/gpt-4o-mini`
- `MQTT_ENABLED=true`
- `MQTT_BROKER_URL=mqtts://<broker-host>:8883`
- `MQTT_USERNAME=nexus_backend`
- `MQTT_PASSWORD=<strong-mqtt-password>`

## 3. Post-Deploy Verification
1. `GET https://YOUR_DOMAIN/api/health` -> verify `status: "ok"` and `dbMode: "postgresql"`.
2. Verify `POST /api/auth/register` & `/api/auth/login` + refresh rotation.
3. Verify OpenRouter + AURA chat and MQTTS connectivity.
