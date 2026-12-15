/*
 * NEXUS Smart Home AI — Direct Wi-Fi Arduino Server
 * -------------------------------------------------
 * Compatible with:
 *   - Arduino Uno R4 WiFi  (uses WiFiS3.h — built into Arduino UNO R4 Boards)
 *   - Arduino Nano 33 IoT  (uses WiFiNINA.h)
 *
 * Works DIRECTLY with the existing NEXUS Smart Home mobile APK over local Wi-Fi
 * with NO computer server and NO APK rebuild required!
 *
 * Setup steps:
 *   1. Edit WIFI_SSID and WIFI_PASS below to match your Wi-Fi router (2.4 GHz).
 *   2. Set RELAY_ACTIVE_LOW = true if you use standard Active-LOW relay modules,
 *      or false if you use LEDs / Active-HIGH relays.
 *   3. Upload to your board and open Serial Monitor at 115200 baud to see the IP.
 *   4. In the NEXUS mobile app:
 *        Settings -> Backend URL -> http://<ARDUINO_IP>   (e.g. http://192.168.1.50)
 *        Settings -> Account & Sync -> Login with any email & password (e.g. arduino@nexus.local / 123456)
 *   5. Control lights & plugs from the NEXUS app — your Arduino pins switch immediately!
 */

#if defined(ARDUINO_UNOR4_WIFI)
  #include <WiFiS3.h>
  const char* BOARD_NAME = "Arduino Uno R4 WiFi";
#else
  #include <WiFiNINA.h>
  const char* BOARD_NAME = "Arduino Nano 33 IoT";
#endif

// ===================== 1. Wi-Fi Settings =====================
const char* WIFI_SSID = "YOUR_WIFI_NAME";      // <-- اسم شبكة الواي فاي (2.4GHz)
const char* WIFI_PASS = "YOUR_WIFI_PASSWORD";  // <-- كلمة سر الواي فاي

// Optional: set true for standard blue relay modules that trigger on LOW
//           set false for LEDs or Active-HIGH relays
const bool RELAY_ACTIVE_LOW = false;

// HTTP server port (80 means you only type http://192.168.x.x in the app)
const uint16_t SERVER_PORT = 80;

// ===================== 2. Pin Mapping =====================
// Maps NEXUS mobile app device IDs directly to Arduino digital pins.
struct NexusRelayDevice {
  const char* id;
  const char* label;
  uint8_t pin;
  bool isOn;
};

NexusRelayDevice devices[] = {
  { "dev_living_light",  "Living Room Light", 2, false }, // Pin D2 - إضاءة غرفة المعيشة
  { "dev_bedroom_light", "Bedroom Light",     3, false }, // Pin D3 - إضاءة غرفة النوم
  { "dev_kitchen_light", "Kitchen Light",     4, false }, // Pin D4 - إضاءة المطبخ
  { "dev_terrace_light", "Terrace Lights",    5, false }, // Pin D5 - كلوبات الطارمة
  { "dev_living_plug",   "Smart TV Plug",     6, false }, // Pin D6 - مقبس التلفاز الذكي
  { "dev_kitchen_plug",  "Coffee Maker Plug", 7, false }, // Pin D7 - مقبس القهوة الذكي
  { "dev_living_ac",     "Living Room AC",    8, false }, // Pin D8 - مكيف غرفة المعيشة
  { "dev_bedroom_ac",    "Bedroom AC",        9, false }, // Pin D9 - مكيف غرفة النوم
};

const int DEVICE_COUNT = sizeof(devices) / sizeof(devices[0]);

WiFiServer server(SERVER_PORT);
unsigned long lastWifiCheckMs = 0;

// ===================== Hardware Helpers =====================
String ipToString(const IPAddress& ip) {
  return String(ip[0]) + "." + String(ip[1]) + "." + String(ip[2]) + "." + String(ip[3]);
}

void applyRelayOutput(int index, bool turnOn) {
  if (index < 0 || index >= DEVICE_COUNT) return;
  devices[index].isOn = turnOn;
  bool pinLevel = RELAY_ACTIVE_LOW ? !turnOn : turnOn;
  digitalWrite(devices[index].pin, pinLevel ? HIGH : LOW);

  Serial.print("[NEXUS] ");
  Serial.print(devices[index].id);
  Serial.print(" (Pin D");
  Serial.print(devices[index].pin);
  Serial.print(") -> ");
  Serial.println(turnOn ? "ON" : "OFF");
}

void blinkStatusLed() {
  digitalWrite(LED_BUILTIN, HIGH);
  delay(45);
  digitalWrite(LED_BUILTIN, LOW);
}

int findDeviceIndex(const String& deviceId) {
  for (int i = 0; i < DEVICE_COUNT; i++) {
    if (deviceId == devices[i].id) {
      return i;
    }
  }
  return -1;
}

// ===================== Wi-Fi Management =====================
void connectWiFi() {
  if (WiFi.status() == WL_CONNECTED) return;

  Serial.println();
  Serial.print("[WiFi] Connecting to: ");
  Serial.println(WIFI_SSID);

  WiFi.begin(WIFI_SSID, WIFI_PASS);
  unsigned long startMs = millis();
  while (WiFi.status() != WL_CONNECTED && millis() - startMs < 20000) {
    delay(500);
    Serial.print(".");
  }
  Serial.println();

  if (WiFi.status() == WL_CONNECTED) {
    // Wait briefly until DHCP assigns a non-zero IP (important on Uno R4 WiFi)
    unsigned long ipWait = millis();
    while (WiFi.localIP()[0] == 0 && millis() - ipWait < 5000) {
      delay(200);
    }

    Serial.println("==========================================");
    Serial.print("[WiFi] Connected! Board: ");
    Serial.println(BOARD_NAME);
    Serial.print("[WiFi] Arduino IP: ");
    Serial.println(WiFi.localIP());
    Serial.print("[NEXUS] Enter this Backend URL in the mobile app: http://");
    Serial.print(WiFi.localIP());
    if (SERVER_PORT != 80) {
      Serial.print(":");
      Serial.print(SERVER_PORT);
    }
    Serial.println();
    Serial.println("==========================================");
  } else {
    Serial.println("[WiFi] Connection failed. Will retry automatically...");
  }
}

// ===================== HTTP Response Helpers =====================
void sendHttpResponse(WiFiClient& client, int statusCode, const char* statusText,
                      const char* contentType, const String& body) {
  client.print("HTTP/1.1 ");
  client.print(statusCode);
  client.print(" ");
  client.println(statusText);
  client.print("Content-Type: ");
  client.println(contentType);
  client.println("Access-Control-Allow-Origin: *");
  client.println("Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS");
  client.println("Access-Control-Allow-Headers: Content-Type, Authorization");
  client.print("Content-Length: ");
  client.println(body.length());
  client.println("Connection: close");
  client.println();
  client.print(body);
}

void sendJson(WiFiClient& client, int statusCode, const String& jsonBody) {
  const char* text = (statusCode == 200) ? "OK" : (statusCode == 400 ? "Bad Request" : "Not Found");
  sendHttpResponse(client, statusCode, text, "application/json; charset=utf-8", jsonBody);
}

String buildDevicesJsonArray() {
  String out = "[";
  for (int i = 0; i < DEVICE_COUNT; i++) {
    if (i > 0) out += ",";
    out += "{\"id\":\"";
    out += devices[i].id;
    out += "\",\"name\":\"";
    out += devices[i].label;
    out += "\",\"pin\":";
    out += String(devices[i].pin);
    out += ",\"is_on\":";
    out += devices[i].isOn ? "true" : "false";
    out += ",\"is_online\":true,\"source_mode\":\"real\"}";
  }
  out += "]";
  return out;
}

String buildControlWebPage() {
  String html = "<!DOCTYPE html><html lang='ar' dir='rtl'><head><meta charset='utf-8'>";
  html += "<meta name='viewport' content='width=device-width,initial-scale=1'>";
  html += "<title>NEXUS Arduino Control</title>";
  html += "<style>body{font-family:sans-serif;background:#0b1220;color:#f1f5f9;margin:0;padding:18px}";
  html += "h2{color:#22d3ee;margin:0 0 8px}p{color:#94a3b8;font-size:13px}";
  html += ".grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(160px,1fr));gap:12px;margin-top:16px}";
  html += ".card{background:#162033;border:1px solid #26354f;border-radius:14px;padding:14px;text-align:center}";
  html += ".pin{font-size:12px;color:#94a3b8;margin:4px 0 10px}";
  html += "a.btn{display:block;padding:10px;border-radius:10px;text-decoration:none;font-weight:bold;color:#0b1220}";
  html += ".on{background:#22d3ee}.off{background:#334155;color:#e2e8f0}</style></head><body>";
  html += "<h2>NEXUS Arduino Wi-Fi</h2><p>";
  html += BOARD_NAME;
  html += " | IP: ";
  html += ipToString(WiFi.localIP());
  html += "</p><div class='grid'>";
  for (int i = 0; i < DEVICE_COUNT; i++) {
    html += "<div class='card'><div><b>";
    html += devices[i].label;
    html += "</b></div><div class='pin'>";
    html += devices[i].id;
    html += " • Pin D";
    html += String(devices[i].pin);
    html += "</div><a class='btn ";
    html += devices[i].isOn ? "on" : "off";
    html += "' href='/toggle?id=";
    html += devices[i].id;
    html += "'>";
    html += devices[i].isOn ? "ON / شغال" : "OFF / مطفي";
    html += "</a></div>";
  }
  html += "</div></body></html>";
  return html;
}

// ===================== Request Router =====================
void handleClient(WiFiClient& client) {
  unsigned long startMs = millis();
  while (client.connected() && !client.available() && millis() - startMs < 1500) {
    delay(2);
  }
  if (!client.available()) return;

  // 1. Read request line: e.g. "POST /api/devices/dev_living_light/command HTTP/1.1"
  String reqLine = client.readStringUntil('\n');
  reqLine.trim();
  if (reqLine.length() == 0) return;

  int sp1 = reqLine.indexOf(' ');
  int sp2 = reqLine.indexOf(' ', sp1 + 1);
  if (sp1 < 0 || sp2 < 0) {
    sendJson(client, 400, "{\"error\":\"Malformed HTTP request\"}");
    return;
  }
  String method = reqLine.substring(0, sp1);
  String fullPath = reqLine.substring(sp1 + 1, sp2);

  // Separate path and query string
  String path = fullPath;
  String query = "";
  int qIdx = fullPath.indexOf('?');
  if (qIdx >= 0) {
    path = fullPath.substring(0, qIdx);
    query = fullPath.substring(qIdx + 1);
  }

  // 2. Read headers and extract Content-Length
  int contentLength = 0;
  unsigned long hdrStart = millis();
  while (client.connected() && millis() - hdrStart < 1500) {
    String line = client.readStringUntil('\n');
    line.trim();
    if (line.length() == 0) break; // End of headers

    String lower = line;
    lower.toLowerCase();
    if (lower.startsWith("content-length:")) {
      contentLength = line.substring(15).toInt();
    }
  }

  // 3. Read request body if present (capped at 1024 bytes for safety)
  String body = "";
  if (contentLength > 0) {
    int toRead = contentLength > 1024 ? 1024 : contentLength;
    body.reserve(toRead);
    unsigned long bodyStart = millis();
    while ((int)body.length() < toRead && millis() - bodyStart < 1500) {
      if (client.available()) {
        body += (char)client.read();
      } else {
        delay(2);
      }
    }
  }

  Serial.print("[HTTP] ");
  Serial.print(method);
  Serial.print(" ");
  Serial.println(fullPath);

  // CORS preflight
  if (method == "OPTIONS") {
    sendHttpResponse(client, 204, "No Content", "text/plain", "");
    return;
  }

  // Browser quick-test control page
  if (method == "GET" && path == "/") {
    sendHttpResponse(client, 200, "OK", "text/html; charset=utf-8", buildControlWebPage());
    return;
  }

  // Browser quick-toggle link: /toggle?id=dev_living_light
  if (method == "GET" && path == "/toggle") {
    if (query.startsWith("id=")) {
      String id = query.substring(3);
      int idx = findDeviceIndex(id);
      if (idx >= 0) {
        applyRelayOutput(idx, !devices[idx].isOn);
        blinkStatusLed();
      }
    }
    client.println("HTTP/1.1 302 Found");
    client.println("Location: /");
    client.println("Connection: close");
    client.println();
    return;
  }

  // NEXUS Health check: GET /api/health
  if (method == "GET" && path == "/api/health") {
    String resp = "{\"status\":\"ok\",\"database\":{\"connected\":true,\"mode\":\"arduino_wifi\"},\"aiProvider\":\"arduino_direct\",\"board\":\"";
    resp += BOARD_NAME;
    resp += "\"}";
    sendJson(client, 200, resp);
    return;
  }

  // NEXUS System status: GET /api/system/status
  if (method == "GET" && path == "/api/system/status") {
    String resp = "{\"status\":\"ok\",\"board\":\"";
    resp += BOARD_NAME;
    resp += "\",\"ip\":\"";
    resp += ipToString(WiFi.localIP());
    resp += "\",\"rssi\":";
    resp += String(WiFi.RSSI());
    resp += ",\"devices\":";
    resp += buildDevicesJsonArray();
    resp += "}";
    sendJson(client, 200, resp);
    return;
  }

  // NEXUS Auth (accepts local direct login/register from the mobile app)
  if (method == "POST" && (path == "/api/auth/login" || path == "/api/auth/register")) {
    String resp = "{\"user\":{\"id\":\"usr_arduino\",\"name\":\"NEXUS Arduino\",\"email\":\"arduino@nexus.local\"},"
                  "\"accessToken\":\"nexus_arduino_local_token\","
                  "\"refreshToken\":\"nexus_arduino_local_refresh\"}";
    sendJson(client, 200, resp);
    blinkStatusLed();
    return;
  }

  if (method == "POST" && path == "/api/auth/refresh") {
    sendJson(client, 200,
             "{\"accessToken\":\"nexus_arduino_local_token\",\"refreshToken\":\"nexus_arduino_local_refresh\"}");
    return;
  }

  if (method == "POST" && path == "/api/auth/logout") {
    sendJson(client, 200, "{\"ok\":true}");
    return;
  }

  if (method == "GET" && path == "/api/auth/profile") {
    sendJson(client, 200,
             "{\"user\":{\"id\":\"usr_arduino\",\"name\":\"NEXUS Arduino\",\"email\":\"arduino@nexus.local\"}}");
    return;
  }

  // NEXUS Dashboard summary: GET /api/dashboard/summary
  if (method == "GET" && path == "/api/dashboard/summary") {
    int onCount = 0;
    for (int i = 0; i < DEVICE_COUNT; i++) {
      if (devices[i].isOn) onCount++;
    }
    String resp = "{\"devices\":{\"realConnected\":";
    resp += String(DEVICE_COUNT);
    resp += ",\"active\":";
    resp += String(onCount);
    resp += ",\"offline\":0},\"energy\":{\"dailyKwh\":0.5,\"monthlyKwh\":15.0},\"updatedAt\":\"2026-01-01T00:00:00Z\"}";
    sendJson(client, 200, resp);
    return;
  }

  // NEXUS List devices: GET /api/devices
  if (method == "GET" && path == "/api/devices") {
    sendJson(client, 200, String("{\"devices\":") + buildDevicesJsonArray() + "}");
    return;
  }

  // NEXUS Device Command: POST /api/devices/<deviceId>/command
  if (method == "POST" && path.length() > 21 &&
      path.startsWith("/api/devices/") && path.endsWith("/command")) {
    String deviceId = path.substring(13, path.length() - 8);
    int idx = findDeviceIndex(deviceId);

    bool nextState = false;
    bool stateSpecified = false;
    if (body.indexOf("turn_on") >= 0 || body.indexOf("\"lock\"") >= 0) {
      nextState = true;
      stateSpecified = true;
    } else if (body.indexOf("turn_off") >= 0 || body.indexOf("\"unlock\"") >= 0) {
      nextState = false;
      stateSpecified = true;
    } else if (body.indexOf("toggle") >= 0 && idx >= 0) {
      nextState = !devices[idx].isOn;
      stateSpecified = true;
    }

    if (idx >= 0) {
      if (stateSpecified) {
        applyRelayOutput(idx, nextState);
        blinkStatusLed();
      }
      String resp = "{\"ok\":true,\"deviceId\":\"";
      resp += devices[idx].id;
      resp += "\",\"pin\":";
      resp += String(devices[idx].pin);
      resp += ",\"isOn\":";
      resp += devices[idx].isOn ? "true" : "false";
      resp += ",\"hardwareAcknowledged\":true}";
      sendJson(client, 200, resp);
      return;
    }

    // Unmapped device ID (e.g. camera/custom): acknowledge cleanly without erroring the app
    String resp = "{\"ok\":true,\"deviceId\":\"";
    resp += deviceId;
    resp += "\",\"mapped\":false,\"hardwareAcknowledged\":true}";
    sendJson(client, 200, resp);
    return;
  }

  // NEXUS Device source mode update: POST /api/devices/<deviceId>/source
  if (method == "POST" && path.startsWith("/api/devices/") && path.endsWith("/source")) {
    sendJson(client, 200, "{\"ok\":true}");
    return;
  }

  // NEXUS Create device: POST /api/devices
  if (method == "POST" && path == "/api/devices") {
    sendJson(client, 200, "{\"ok\":true}");
    return;
  }

  // Fallback for any other /api/* request
  if (path.startsWith("/api/")) {
    sendJson(client, 200, "{\"ok\":true}");
    return;
  }

  sendJson(client, 404, "{\"error\":\"Not found\"}");
}

// ===================== Arduino Lifecycle =====================
void setup() {
  Serial.begin(115200);
  unsigned long serialWait = millis();
  while (!Serial && millis() - serialWait < 2000) {
    delay(10);
  }

  pinMode(LED_BUILTIN, OUTPUT);
  digitalWrite(LED_BUILTIN, LOW);

  for (int i = 0; i < DEVICE_COUNT; i++) {
    pinMode(devices[i].pin, OUTPUT);
    applyRelayOutput(i, devices[i].isOn);
  }

  Serial.println("Starting NEXUS Direct Wi-Fi Arduino Server...");
  connectWiFi();
  server.begin();
}

void loop() {
  // Auto-reconnect Wi-Fi if router drops
  if (millis() - lastWifiCheckMs > 10000) {
    lastWifiCheckMs = millis();
    if (WiFi.status() != WL_CONNECTED) {
      connectWiFi();
      server.begin();
    }
  }

  WiFiClient client = server.available();
  if (client) {
    handleClient(client);
    delay(2);
    client.stop();
  }
}
