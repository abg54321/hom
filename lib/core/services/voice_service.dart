import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';

class VoiceService {
  final SpeechToText _stt = SpeechToText();
  final FlutterTts _tts = FlutterTts();
  bool _sttInitialized = false;
  bool _ttsInitialized = false;

  Future<bool> ensureMicPermission() async {
    try {
      final status = await Permission.microphone.status;
      if (status.isGranted) return true;
      final req = await Permission.microphone.request();
      return req.isGranted;
    } catch (e) {
      debugPrint('Mic permission check failed: $e');
      return false;
    }
  }

  Future<bool> initStt() async {
    if (_sttInitialized) return true;
    try {
      final granted = await ensureMicPermission();
      if (!granted) return false;
      _sttInitialized = await _stt.initialize(
        onError: (err) => debugPrint('STT error: $err'),
      );
      return _sttInitialized;
    } catch (e) {
      debugPrint('STT init failed: $e');
      return false;
    }
  }

  Future<void> startListening({
    required String languageCode,
    required ValueChanged<String> onResult,
    VoidCallback? onDone,
  }) async {
    final ok = await initStt();
    if (!ok) {
      onDone?.call();
      return;
    }
    final localeId = languageCode == 'ar' ? 'ar-SA' : 'en-US';
    await _stt.listen(
      listenOptions: SpeechListenOptions(
        listenMode: ListenMode.confirmation,
        localeId: localeId,
      ),
      onResult: (result) {
        if (result.recognizedWords.isNotEmpty) {
          onResult(result.recognizedWords);
        }
        if (result.finalResult) {
          onDone?.call();
        }
      },
    );
  }

  Future<void> stopListening() async {
    try {
      await _stt.stop();
    } catch (_) {}
  }

  Future<void> speak(String text, {required String languageCode}) async {
    try {
      if (!_ttsInitialized) {
        await _tts.setSpeechRate(0.5);
        await _tts.setVolume(1.0);
        _ttsInitialized = true;
      }
      await _tts.setLanguage(languageCode == 'ar' ? 'ar-SA' : 'en-US');
      await _tts.speak(text);
    } catch (e) {
      debugPrint('TTS error: $e');
    }
  }

  Future<void> stopSpeaking() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
