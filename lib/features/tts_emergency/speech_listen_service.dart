import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Dịch vụ nhận diện giọng nói (Speech-to-Text) cho chiều giao tiếp ngược:
/// người đối diện nói → hiển thị chữ lớn cho người khiếm thính đọc.
class SpeechListenService {
  SpeechListenService();

  final SpeechToText _stt = SpeechToText();
  bool _initialized = false;

  bool get isListening => _stt.isListening;
  bool get isAvailable => _initialized;

  Future<bool> initialize({
    void Function(String status)? onStatus,
    void Function(String error)? onError,
  }) async {
    if (_initialized) return true;
    try {
      _initialized = await _stt.initialize(
        onStatus: (status) => onStatus?.call(status),
        onError: (err) => onError?.call(err.errorMsg),
      );
      return _initialized;
    } catch (e) {
      debugPrint('Khởi tạo Speech-to-Text thất bại: $e');
      _initialized = false;
      return false;
    }
  }

  Future<bool> startListening({
    required ValueChanged<String> onResult,
    String localeId = 'vi_VN',
  }) async {
    if (!_initialized) {
      final ok = await initialize();
      if (!ok) return false;
    }
    try {
      await _stt.listen(
        localeId: localeId,
        listenOptions: SpeechListenOptions(
          partialResults: true,
          cancelOnError: false,
        ),
        onResult: (res) => onResult(res.recognizedWords),
      );
      return true;
    } catch (e) {
      debugPrint('Bắt đầu nghe STT thất bại: $e');
      return false;
    }
  }

  Future<void> stop() async {
    try {
      await _stt.stop();
    } catch (e) {
      debugPrint('Dừng STT thất bại: $e');
    }
  }
}
