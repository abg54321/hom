#include <Arduino.h>
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include <PubSubClient.h>
#include <ArduinoJson.h>
#include <Preferences.h>
#include <time.h>

#if __has_include("nexus_config.h")
  #include "nexus_config.h"
#else
  #include "nexus_config.example.h"
#endif

// Persistent NVS storage for Device Secret (never hardcoded in source)
Preferences prefs;
String deviceSecret;
bool deviceIsOn = false;
unsigned long lastTelemetryMs = 0;
unsigned long lastMqttReconnectMs = 0;
unsigned long mqttBackoffMs = 2000;
uint32_t nonceCounter = 0;

WiFiClient plainClient;
WiFiClientSecure secureClient;
PubSubClient mqttClient;

String topicState() {
  return String("nexus/") + NEXUS_HOME_ID + "/" + NEXUS_ROOM_ID + "/" + NEXUS_DEVICE_ID + "/state";
}

String topicTelemetry() {
  return String("nexus/") + NEXUS_HOME_ID + "/" + NEXUS_ROOM_ID + "/" + NEXUS_DEVICE_ID + "/telemetry";
}

String topicCommand() {
  return String("nexus/") + NEXUS_HOME_ID + "/" + NEXUS_ROOM_ID + "/" + NEXUS_DEVICE_ID + "/command";
}

String currentIsoTimestamp() {
  struct tm timeinfo;
  if (!getLocalTime(&timeinfo, 1000)) {
    return "1970-01-01T00:00:00Z";
  }
  char buf[32];
  strftime(buf, sizeof(buf), "%Y-%m-%dT%H:%M:%SZ", &timeinfo);
  return String(buf);
}

String nextNonce() {
  nonceCounter++;
  return String(NEXUS_HARDWARE_ID) + "_" + String((uint32_t)esp_random(), HEX) + "_" + String(nonceCounter);
}

void ensureWifiConnected() {
  if (WiFi.status() == WL_CONNECTED) return;

  WiFi.mode(WIFI_STA);
  WiFi.begin(NEXUS_WIFI_SSID, NEXUS_WIFI_PASSWORD);
  Serial.print("[WiFi] Connecting");
  unsigned long start = millis();
  while (WiFi.status() != WL_CONNECTED && millis() - start < 15000) {
    delay(500);
    Serial.print(".");
  }
  if (WiFi.status() == WL_CONNECTED) {
    Serial.printf("\n[WiFi] Connected, IP: %s\n", WiFi.localIP().toString().c_str());
    configTime(0, 0, "pool.ntp.org", "time.nist.gov");
  } else {
    Serial.println("\n[WiFi] Connection timeout; will retry without blocking local safety.");
  }
}

bool performPairingIfNeeded() {
  prefs.begin("nexus_hw", false);
  deviceSecret = prefs.getString("device_secret", "");
  if (deviceSecret.length() >= 32) {
    Serial.println("[Pairing] Loaded verified device secret from NVS.");
    return true;
  }

  String pairingToken = String(NEXUS_PAIRING_TOKEN);
  if (pairingToken.length() == 0) {
    Serial.println("[Pairing] No secret in NVS and no NEXUS_PAIRING_TOKEN provided. Waiting.");
    return false;
  }

  if (WiFi.status() != WL_CONNECTED) return false;

  WiFiClientSecure httpsClient;
  // In production, load your root CA certificate via httpsClient.setCACert(ROOT_CA_PEM)
  HTTPClient http;
  String url = String(NEXUS_BACKEND_URL) + "/api/hardware/pair/complete";
  if (!http.begin(httpsClient, url)) {
    Serial.println("[Pairing] Failed to initialize HTTPS client.");
    return false;
  }
  http.addHeader("Content-Type", "application/json");

  JsonDocument reqDoc;
  reqDoc["pairing_token"] = pairingToken;
  reqDoc["hardware_id"] = NEXUS_HARDWARE_ID;
  reqDoc["device_id"] = NEXUS_DEVICE_ID;
  String body;
  serializeJson(reqDoc, body);

  int code = http.POST(body);
  String resp = http.getString();
  http.end();

  if (code != 200) {
    Serial.printf("[Pairing] Failed (HTTP %d)\n", code);
    return false;
  }

  JsonDocument respDoc;
  if (deserializeJson(respDoc, resp) != DeserializationError::Ok) {
    Serial.println("[Pairing] Invalid JSON response.");
    return false;
  }

  const char* secret = respDoc["deviceSecret"];
  if (!secret || strlen(secret) < 32) {
    Serial.println("[Pairing] Missing deviceSecret in response.");
    return false;
  }

  deviceSecret = String(secret);
  prefs.putString("device_secret", deviceSecret);
  Serial.println("[Pairing] Pairing complete! Secret persisted in NVS.");
  return true;
}

void publishAuthenticatedState() {
  if (!mqttClient.connected() || deviceSecret.length() < 32) return;

  JsonDocument doc;
  doc["deviceId"] = NEXUS_DEVICE_ID;
  doc["homeId"] = NEXUS_HOME_ID;
  doc["hardwareId"] = NEXUS_HARDWARE_ID;
  doc["deviceSecret"] = deviceSecret;
  doc["ts"] = currentIsoTimestamp();
  doc["nonce"] = nextNonce();
  doc["isOn"] = deviceIsOn;
  doc["isOnline"] = true;

  String out;
  serializeJson(doc, out);
  mqttClient.publish(topicState().c_str(), out.c_str(), true);
}

void publishAuthenticatedTelemetry() {
  if (!mqttClient.connected() || deviceSecret.length() < 32) return;

  // Replace with real sensor driver reads (e.g. DHT22 / PZEM-004T)
  float voltage = 220.0f;
  float current = deviceIsOn ? 0.45f : 0.01f;
  float watts = voltage * current;

  JsonDocument doc;
  doc["deviceId"] = NEXUS_DEVICE_ID;
  doc["homeId"] = NEXUS_HOME_ID;
  doc["hardwareId"] = NEXUS_HARDWARE_ID;
  doc["deviceSecret"] = deviceSecret;
  doc["ts"] = currentIsoTimestamp();
  doc["nonce"] = nextNonce();
  doc["voltage"] = voltage;
  doc["current"] = current;
  doc["watts"] = watts;

  String out;
  serializeJson(doc, out);
  mqttClient.publish(topicTelemetry().c_str(), out.c_str(), false);
}

void onMqttMessage(char* topic, byte* payload, unsigned int length) {
  if (String(topic) != topicCommand()) {
    return; // Ignore any topic not explicitly assigned to this device
  }
  if (deviceSecret.length() < 32) {
    Serial.println("[Security] Ignoring command: device not paired.");
    return;
  }

  JsonDocument doc;
  if (deserializeJson(doc, payload, length) != DeserializationError::Ok) {
    Serial.println("[MQTT] Rejected malformed command JSON.");
    return;
  }

  const char* cmd = doc["command"];
  if (!cmd) return;

  String commandStr(cmd);
  if (commandStr == "turn_on") {
    deviceIsOn = true;
    digitalWrite(NEXUS_RELAY_PIN, HIGH);
    publishAuthenticatedState();
  } else if (commandStr == "turn_off") {
    deviceIsOn = false;
    digitalWrite(NEXUS_RELAY_PIN, LOW);
    publishAuthenticatedState();
  } else {
    Serial.printf("[MQTT] Unsupported command: %s\n", cmd);
  }
}

void ensureMqttConnected() {
  if (mqttClient.connected() || WiFi.status() != WL_CONNECTED || deviceSecret.length() < 32) {
    return;
  }

  unsigned long now = millis();
  if (now - lastMqttReconnectMs < mqttBackoffMs) return;
  lastMqttReconnectMs = now;

  String clientId = String("esp32_") + NEXUS_HARDWARE_ID;
  String lwtTopic = topicState();
  String lwtPayload = "{\"isOnline\":false}";

  Serial.print("[MQTT] Connecting... ");
  bool ok = mqttClient.connect(
    clientId.c_str(),
    NEXUS_MQTT_USER,
    NEXUS_MQTT_PASS,
    lwtTopic.c_str(),
    1,
    true,
    lwtPayload.c_str()
  );

  if (ok) {
    Serial.println("connected.");
    mqttBackoffMs = 2000;
    mqttClient.subscribe(topicCommand().c_str(), 1);
    publishAuthenticatedState();
  } else {
    Serial.printf("failed (rc=%d), retrying with backoff.\n", mqttClient.state());
    mqttBackoffMs = min(mqttBackoffMs * 2, (unsigned long)60000);
  }
}

void setup() {
  Serial.begin(115200);
  pinMode(NEXUS_RELAY_PIN, OUTPUT);
  digitalWrite(NEXUS_RELAY_PIN, LOW);

  if (NEXUS_MQTT_USE_TLS) {
    // Load trusted CA certificate in production: secureClient.setCACert(ROOT_CA_PEM);
    mqttClient.setClient(secureClient);
  } else {
    mqttClient.setClient(plainClient);
  }
  mqttClient.setServer(NEXUS_MQTT_HOST, NEXUS_MQTT_PORT);
  mqttClient.setCallback(onMqttMessage);
  mqttClient.setBufferSize(1024);

  ensureWifiConnected();
  performPairingIfNeeded();
}

void loop() {
  ensureWifiConnected();
  if (deviceSecret.length() < 32) {
    performPairingIfNeeded();
  }
  ensureMqttConnected();
  mqttClient.loop();

  unsigned long now = millis();
  if (now - lastTelemetryMs >= NEXUS_TELEMETRY_MS) {
    lastTelemetryMs = now;
    publishAuthenticatedTelemetry();
  }
}
