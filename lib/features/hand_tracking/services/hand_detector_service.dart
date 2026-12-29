import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/hand_landmark.dart';
import 'landmark_normalizer.dart';

/// Dịch vụ cầu nối nhận diện tối đa 2 bàn tay (42 điểm khớp) từ MediaPipe (Android Native)
/// qua MethodChannel/EventChannel, kèm bộ lọc làm mượt EMA cho từng bàn tay.
class HandDetectorService {
  static const MethodChannel _methodChannel =
      MethodChannel('com.nhom5.handspeak/hand_landmarker');
  static const EventChannel _eventChannel =
      EventChannel('com.nhom5.handspeak/hand_landmarker_stream');

  static const int _valuesPerHand = HandLandmarkIndex.count * 3;
  static const int maxHands = 2;

  final StreamController<List<HandPoint>> _landmarkController =
      StreamController<List<HandPoint>>.broadcast();
  final StreamController<List<List<HandPoint>>> _handsController =
      StreamController<List<List<HandPoint>>>.broadcast();

  StreamSubscription<dynamic>? _nativeSub;
  final List<List<HandPoint>?> _smoothedHands = List<List<HandPoint>?>.filled(
    maxHands,
    null,
  );
  bool _isNativeReady = false;
  bool _isProcessingFrame = false;
  String? _statusMessage;

  /// Stream bàn tay chính (21 khớp) — giữ tương thích ngược.
  Stream<List<HandPoint>> get landmarkStream => _landmarkController.stream;

  /// Stream tất cả bàn tay phát hiện được (0, 1 hoặc 2 bàn tay, mỗi tay 21 khớp).
  Stream<List<List<HandPoint>>> get handsStream => _handsController.stream;

  bool get isNativeReady => _isNativeReady;

  String? get statusMessage => _statusMessage;

  /// Khởi tạo MediaPipe Hand Landmarker phía Android native (nếu khả dụng).
  Future<bool> initialize() async {
    try {
      final ready = await _methodChannel.invokeMethod<bool>('initialize');
      _isNativeReady = ready ?? false;
      if (_isNativeReady) {
        _statusMessage = 'MediaPipe 2 bàn tay (42 khớp) đã sẵn sàng';
        _nativeSub?.cancel();
        _nativeSub = _eventChannel.receiveBroadcastStream().listen(
          _handleNativeEvent,
          onError: (Object error) {
            debugPrint('HandDetectorService stream error: $error');
          },
        );
      } else {
        _statusMessage =
            'Chưa có model hand_landmarker.task — không khởi tạo được MediaPipe.';
      }
      return _isNativeReady;
    } on MissingPluginException {
      _isNativeReady = false;
      _statusMessage =
          'Chưa gắn native MediaPipe trên thiết bị này.';
      return false;
    } on PlatformException catch (e) {
      _isNativeReady = false;
      _statusMessage = e.message ?? 'Không khởi tạo được MediaPipe native.';
      return false;
    }
  }

  /// Gửi khung hình YUV420 từ CameraController sang native MediaPipe (non-blocking).
  Future<void> processCameraImage(
    CameraImage image,
    int sensorOrientation,
  ) async {
    if (!_isNativeReady || _isProcessingFrame) return;
    _isProcessingFrame = true;
    try {
      final yPlane = image.planes.isNotEmpty ? image.planes[0].bytes : Uint8List(0);
      final uPlane = image.planes.length > 1 ? image.planes[1].bytes : Uint8List(0);
      final vPlane = image.planes.length > 2 ? image.planes[2].bytes : Uint8List(0);

      await _methodChannel.invokeMethod<void>('processFrame', {
        'width': image.width,
        'height': image.height,
        'rotation': sensorOrientation,
        'yBytes': yPlane,
        'uBytes': uPlane,
        'vBytes': vPlane,
        'yRowStride': image.planes.isNotEmpty ? image.planes[0].bytesPerRow : 0,
        'uvRowStride': image.planes.length > 1 ? image.planes[1].bytesPerRow : 0,
        'uvPixelStride':
            image.planes.length > 1 ? (image.planes[1].bytesPerPixel ?? 1) : 1,
      });
    } on PlatformException catch (e) {
      debugPrint('HandDetectorService processFrame error: ${e.message}');
    } finally {
      _isProcessingFrame = false;
    }
  }

  /// Bơm trực tiếp 21 điểm khớp (dùng cho kiểm thử).
  void emitSimulatedLandmarks(List<HandPoint> landmarks) {
    if (_landmarkController.isClosed || _handsController.isClosed) return;
    if (landmarks.length < HandLandmarkIndex.count) {
      _clearSmoothed();
      _landmarkController.add(const []);
      _handsController.add(const []);
      return;
    }
    final smoothed = LandmarkNormalizer.smoothLandmarks(
      _smoothedHands[0],
      landmarks,
      alpha: 0.7,
    );
    _smoothedHands[0] = smoothed;
    _smoothedHands[1] = null;
    _landmarkController.add(smoothed);
    _handsController.add([smoothed]);
  }

  void _clearSmoothed() {
    for (var i = 0; i < _smoothedHands.length; i++) {
      _smoothedHands[i] = null;
    }
  }

  void _handleNativeEvent(dynamic event) {
    if (_landmarkController.isClosed || _handsController.isClosed) return;
    if (event is! List || event.length < _valuesPerHand) {
      _clearSmoothed();
      _landmarkController.add(const []);
      _handsController.add(const []);
      return;
    }

    final handCount = (event.length ~/ _valuesPerHand).clamp(0, maxHands);
    final resultHands = <List<HandPoint>>[];

    for (var h = 0; h < handCount; h++) {
      final offset = h * _valuesPerHand;
      final raw = List<HandPoint>.generate(HandLandmarkIndex.count, (i) {
        final base = offset + i * 3;
        return HandPoint(
          (event[base] as num).toDouble(),
          (event[base + 1] as num).toDouble(),
          (event[base + 2] as num).toDouble(),
        );
      });
      final smoothed = LandmarkNormalizer.smoothLandmarks(
        _smoothedHands[h],
        raw,
        alpha: 0.55,
      );
      _smoothedHands[h] = smoothed;
      resultHands.add(smoothed);
    }

    for (var h = handCount; h < maxHands; h++) {
      _smoothedHands[h] = null;
    }

    _handsController.add(resultHands);
    _landmarkController.add(resultHands.isNotEmpty ? resultHands.first : const []);
  }

  Future<void> dispose() async {
    await _nativeSub?.cancel();
    _nativeSub = null;
    if (_isNativeReady) {
      try {
        await _methodChannel.invokeMethod<void>('dispose');
      } catch (_) {}
    }
    await _handsController.close();
    await _landmarkController.close();
  }
}
