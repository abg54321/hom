# NEXUS Smart Home AI — Android Release Keystore Setup

1. Generate a private release keystore locally (keep the file and passwords outside the repository):
   ```powershell
   keytool -genkey -v -keystore E:\nexus-release-key.jks -keyalg RSA -keysize 2048 -validity 10000 -alias nexus_release
   ```
2. Copy `android/key.properties.example` to `android/key.properties` (excluded from Git via `.gitignore`):
   ```properties
   storePassword=YOUR_STORE_PASSWORD
   keyPassword=YOUR_KEY_PASSWORD
   keyAlias=nexus_release
   storeFile=E:/nexus-release-key.jks
   ```
3. Build the signed Release APK / AppBundle with your production HTTPS backend URL:
   ```powershell
   flutter build apk --release --dart-define=BACKEND_URL=https://YOUR_DOMAIN
   flutter build appbundle --release --dart-define=BACKEND_URL=https://YOUR_DOMAIN
   ```
