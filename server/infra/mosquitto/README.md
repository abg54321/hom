# Mosquitto Setup for NEXUS Smart Home AI

1. Create the Mosquitto password file (do NOT commit `passwd` to Git):
```bash
docker run --rm -v "$(pwd):/work" eclipse-mosquitto:2 \
  mosquitto_passwd -b -c /work/passwd nexus_backend "<STRONG_MQTT_PASSWORD>"
```
2. Start PostgreSQL and Mosquitto:
```bash
cd server
docker compose up -d
```
3. Configure `server/.env` with `DATABASE_URL`, `MQTT_USERNAME=nexus_backend`, and `MQTT_PASSWORD=<STRONG_MQTT_PASSWORD>`.
