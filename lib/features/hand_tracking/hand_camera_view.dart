import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/models/models.dart';
import 'data/default_gesture_templates.dart';
import 'models/gesture_template.dart';
import 'models/hand_landmark.dart';
import 'models/scoring_result.dart';
import 'services/gesture_classifier.dart';
import 'services/hand_detector_service.dart';
import 'services/template_scorer.dart';
import 'widgets/hand_skeleton_painter.dart';
import 'widgets/live_score_overlay.dart';
import 'widgets/template_guide_painter.dart';

typedef GestureDetectedCallback = void Function(String maNhanDienAI);

/// Widget camera nhận diện 21 điểm khớp bàn tay, vẽ khung xương trực tiếp
/// và hỗ trợ 2 chế độ:
/// 1. **Giao tiếp** (`targetTemplate == null`): nhận diện cử chỉ ổn định -> gọi [onGestureDetected].
/// 2. **Luyện tập theo khuôn** (`targetTemplate != null`): vẽ bóng khuôn cố định sẵn,
///    chấm điểm live 0-100%, tô màu xanh/đỏ từng ngón tay và gọi [onTemplatePassed] khi giữ đạt chuẩn.
class HandCameraView extends StatefulWidget {
  const HandCameraView({
    super.key,
    required this.onGestureDetected,
    this.targetTemplate,
    this.onScoreChanged,
    this.onTemplatePassed,
    this.holdDuration = const Duration(milliseconds: 1200),
    this.enableSimulatorFallback = false,
    this.compactOverlay = false,
    this.borderRadius = 12,
  });

  final GestureDetectedCallback onGestureDetected;

  /// Khuôn cố định sẵn dùng cho chế độ luyện tập & chấm điểm trực tiếp.
  final GestureTemplate? targetTemplate;

  /// Callback trả kết quả chấm điểm trên từng khung hình.
  final ValueChanged<TemplateScoreResult>? onScoreChanged;

  /// Callback được gọi khi người dùng giữ cử chỉ khớp khuôn >= ngưỡng trong [holdDuration].
  final ValueChanged<TemplateScoreResult>? onTemplatePassed;

  /// Thời gian cần giữ đúng tư thế để chốt điểm đạt chuẩn.
  final Duration holdDuration;

  /// Hiện thanh mô phỏng cử chỉ 21 khớp (chỉ bật trong unit test khi cần).
  final bool enableSimulatorFallback;

  /// Khi true, chỉ hiện badge % gọn trên camera (tiêu đề và gợi ý hiển thị bên ngoài camera).
  final bool compactOverlay;

  /// Bo góc khung camera (0 để tràn viền rộng tối đa).
  final double borderRadius;

  @override
  State<HandCameraView> createState() => _HandCameraViewState();
}

class _HandCameraViewState extends State<HandCameraView>
    with WidgetsBindingObserver {
  final HandDetectorService _detector = HandDetectorService();
  final TemplateScorer _scorer = const TemplateScorer();
  final GestureClassifier _classifier = GestureClassifier();

  CameraController? _cameraController;
  List<CameraDescription> _cameras = const [];
  int _selectedCameraIdx = 0;

  StreamSubscription<List<List<HandPoint>>>? _handsSub;
  List<List<HandPoint>> _currentHands = const [];
  int _primaryHandIndex = 0;
  TemplateScoreResult? _currentScore;
  List<TemplateScoreResult> _topPredictions = const [];

  bool _initializing = true;
  bool _permissionDenied = false;
  bool _permissionPermanentlyDenied = false;
  String? _cameraError;
  bool _showSimulatorBar = false;

  DateTime? _passHoldStartedAt;
  bool _hasTriggeredPassForCurrentTemplate = false;
  double _holdProgress = 0.0;

  @override
  void initState() {
    super.initState();
    _showSimulatorBar = widget.enableSimulatorFallback;
    WidgetsBinding.instance.addObserver(this);
    _handsSub = _detector.handsStream.listen(_onHandsUpdated);
    _initPipeline();
  }

  @override
  void didUpdateWidget(covariant HandCameraView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.targetTemplate?.maNhanDienAI !=
        widget.targetTemplate?.maNhanDienAI) {
      // Chỉ đặt lại biến trạng thái cục bộ (tuyệt đối không gọi setState / callback cha trong didUpdateWidget).
      _resetTemplateProgress();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;
    if (state == AppLifecycleState.inactive) {
      _disposeCamera();
    } else if (state == AppLifecycleState.resumed) {
      _startCamera(_selectedCameraIdx);
    }
  }

  Future<void> _initPipeline() async {
    setState(() {
      _initializing = true;
      _cameraError = null;
      _permissionDenied = false;
      _permissionPermanentlyDenied = false;
    });

    final nativeReady = await _detector.initialize();
    if (!mounted) return;
    if (!nativeReady && widget.enableSimulatorFallback) {
      _showSimulatorBar = true;
    }

    try {
      final status = await Permission.camera.request();
      if (!mounted) return;
      if (!status.isGranted) {
        setState(() {
          _initializing = false;
          _permissionDenied = true;
          _permissionPermanentlyDenied = status.isPermanentlyDenied;
        });
        return;
      }

      _cameras = await availableCameras();
      if (!mounted) return;
      if (_cameras.isEmpty) {
        setState(() {
          _initializing = false;
          _cameraError = 'Không tìm thấy camera trên thiết bị.';
          _showSimulatorBar = widget.enableSimulatorFallback;
        });
        return;
      }

      // Ưu tiên camera trước để người dùng nhìn thấy tay mình giống gương (như KVSL)
      final frontIdx = _cameras.indexWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
      );
      _selectedCameraIdx = frontIdx >= 0 ? frontIdx : 0;
      await _startCamera(_selectedCameraIdx);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _cameraError = 'Camera không khả dụng trên môi trường này.';
        _showSimulatorBar = widget.enableSimulatorFallback;
      });
    }
  }

  Future<void> _startCamera(int index) async {
    await _disposeCamera();
    if (index < 0 || index >= _cameras.length) return;

    final description = _cameras[index];
    final controller = CameraController(
      description,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.yuv420,
    );

    try {
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }

      if (_detector.isNativeReady) {
        await controller.startImageStream((CameraImage image) {
          _detector.processCameraImage(image, description.sensorOrientation);
        });
      }

      setState(() {
        _cameraController = controller;
        _initializing = false;
        _cameraError = null;
        if (_detector.isNativeReady) {
          _showSimulatorBar = false;
        }
      });
    } catch (e) {
      await controller.dispose();
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _cameraError = 'Không mở được camera: $e';
        _showSimulatorBar = widget.enableSimulatorFallback;
      });
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2) return;
    _selectedCameraIdx = (_selectedCameraIdx + 1) % _cameras.length;
    await _startCamera(_selectedCameraIdx);
  }

  Future<void> _disposeCamera() async {
    final controller = _cameraController;
    _cameraController = null;
    if (controller == null) return;
    try {
      if (controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }
      await controller.dispose();
    } catch (_) {}
  }

  void _resetTemplateProgress() {
    _passHoldStartedAt = null;
    _hasTriggeredPassForCurrentTemplate = false;
    _holdProgress = 0.0;
    _currentScore = null;
  }

  void _onHandsUpdated(List<List<HandPoint>> hands) {
    if (!mounted) return;
    final target = widget.targetTemplate;
    final validHands = hands
        .where((h) => h.length >= HandLandmarkIndex.count)
        .toList(growable: false);

    if (validHands.isEmpty) {
      _classifier.reset();
      _passHoldStartedAt = null;
      setState(() {
        _currentHands = const [];
        _primaryHandIndex = 0;
        _currentScore = null;
        _topPredictions = const [];
        _holdProgress = 0.0;
      });
      return;
    }

    if (target != null) {
      // Chế độ Luyện tập: chấm điểm tất cả bàn tay hiện có và chọn bàn tay khớp cao nhất
      var bestIdx = 0;
      var bestScore = _scorer.score(validHands[0], target);
      for (var i = 1; i < validHands.length; i++) {
        final s = _scorer.score(validHands[i], target);
        if (s.overallScore > bestScore.overallScore) {
          bestScore = s;
          bestIdx = i;
        }
      }
      widget.onScoreChanged?.call(bestScore);

      var progress = 0.0;
      if (bestScore.isPassing) {
        final now = DateTime.now();
        _passHoldStartedAt ??= now;
        final elapsedMs = now.difference(_passHoldStartedAt!).inMilliseconds;
        progress =
            (elapsedMs / widget.holdDuration.inMilliseconds).clamp(0.0, 1.0);
        if (progress >= 1.0 && !_hasTriggeredPassForCurrentTemplate) {
          _hasTriggeredPassForCurrentTemplate = true;
          widget.onTemplatePassed?.call(bestScore);
          widget.onGestureDetected(target.maNhanDienAI);
        }
      } else {
        _passHoldStartedAt = null;
      }

      setState(() {
        _currentHands = validHands;
        _primaryHandIndex = bestIdx;
        _currentScore = bestScore;
        _holdProgress = progress;
      });
    } else {
      // Chế độ Giao tiếp: chọn bàn tay có độ khớp cử chỉ cao nhất để phân loại, đồng thời vẽ cả 2 tay
      var bestIdx = 0;
      if (validHands.length > 1) {
        var bestTop = -1.0;
        for (var i = 0; i < validHands.length; i++) {
          final ranked = _scorer.rankTemplates(validHands[i]);
          final topScore = ranked.isNotEmpty ? ranked.first.overallScore : 0.0;
          if (topScore > bestTop) {
            bestTop = topScore;
            bestIdx = i;
          }
        }
      }
      final classification = _classifier.processFrame(validHands[bestIdx]);
      if (classification.stableGestureId != null) {
        widget.onGestureDetected(classification.stableGestureId!);
      }
      setState(() {
        _currentHands = validHands;
        _primaryHandIndex = bestIdx;
        _topPredictions = classification.topPredictions;
      });
    }
  }

  /// Bơm 21 điểm mô phỏng của một cử chỉ để xem trực tiếp khung xương,
  /// thanh điểm khuôn chuẩn và gọi callback (hữu ích khi test/máy ảo).
  void _simulateGesture(String maNhanDienAI) {
    final template = DefaultGestureTemplates.findById(maNhanDienAI);
    if (template != null) {
      // Chiếu khuôn chuẩn hóa về hệ tọa độ màn hình [0..1]
      final projected = template.referenceLandmarks
          .map((p) => HandPoint(0.5 + p.x * 0.22, 0.78 + p.y * 0.22, p.z))
          .toList();
      _detector.emitSimulatedLandmarks(projected);

      final target = widget.targetTemplate;
      if (target != null) {
        final score = _scorer.score(projected, target);
        widget.onScoreChanged?.call(score);
        setState(() {
          _currentHands = [projected];
          _primaryHandIndex = 0;
          _currentScore = score;
          _holdProgress = score.isPassing ? 1.0 : 0.0;
        });
        if (score.isPassing && !_hasTriggeredPassForCurrentTemplate) {
          _hasTriggeredPassForCurrentTemplate = true;
          widget.onTemplatePassed?.call(score);
          widget.onGestureDetected(target.maNhanDienAI);
        }
        return;
      }
    }
    widget.onGestureDetected(maNhanDienAI);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _handsSub?.cancel();
    _disposeCamera();
    _detector.dispose();
    super.dispose();
  }

  bool get _isFrontCamera {
    if (_cameras.isEmpty || _selectedCameraIdx >= _cameras.length) return true;
    return _cameras[_selectedCameraIdx].lensDirection ==
        CameraLensDirection.front;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            child: Container(
              color: const Color(0xFF0F172A),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _buildCameraLayer(context),
                  if (widget.targetTemplate != null)
                    CustomPaint(
                      painter: TemplateGuidePainter(
                        template: widget.targetTemplate!,
                        scoreResult: _currentScore,
                      ),
                    ),
                  if (_currentHands.isNotEmpty)
                    CustomPaint(
                      painter: HandSkeletonPainter(
                        hands: _currentHands,
                        primaryHandIndex: _primaryHandIndex,
                        scoreResult: _currentScore,
                        mirrorX: _isFrontCamera && _detector.isNativeReady,
                      ),
                    ),
                  LiveScoreOverlay(
                    targetTemplate: widget.targetTemplate,
                    scoreResult: _currentScore,
                    holdProgress: _holdProgress,
                    topPredictions: _topPredictions,
                    compactHeader: widget.compactOverlay,
                  ),
                  _buildTopControls(),
                ],
              ),
            ),
          ),
        ),
        if (widget.enableSimulatorFallback && _showSimulatorBar)
          _buildSimulatorPanel(context),
      ],
    );
  }

  Widget _buildCameraLayer(BuildContext context) {
    if (_permissionDenied) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.videocam_off, size: 56, color: Colors.white70),
              const SizedBox(height: 12),
              const Text(
                'Ứng dụng cần quyền Camera để nhận diện bàn tay.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 16),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _permissionPermanentlyDenied
                    ? openAppSettings
                    : _initPipeline,
                icon: const Icon(Icons.settings),
                label: Text(
                  _permissionPermanentlyDenied
                      ? 'Mở Cài đặt ứng dụng'
                      : 'Cấp quyền Camera',
                ),
              ),
            ],
          ),
        ),
      );
    }

    final controller = _cameraController;
    if (controller != null && controller.value.isInitialized) {
      return FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: controller.value.previewSize?.height ?? 720,
          height: controller.value.previewSize?.width ?? 1280,
          child: CameraPreview(controller),
        ),
      );
    }

    if (_initializing) {
      return const Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: EdgeInsets.all(8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: Color(0xFF38BDF8)),
                SizedBox(height: 10),
                Text(
                  'Đang khởi động camera nhận diện 21 khớp...',
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.pan_tool_alt, size: 42, color: Color(0xFF38BDF8)),
            const SizedBox(height: 8),
            Text(
              _cameraError ?? 'Chế độ mô phỏng khung xương 21 khớp',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 14),
            ),
            if (_detector.statusMessage != null) ...[
              const SizedBox(height: 6),
              Text(
                _detector.statusMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTopControls() {
    return Positioned(
      right: 8,
      top: 8,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_cameras.length >= 2)
            IconButton.filledTonal(
              tooltip: 'Đổi camera trước/sau',
              onPressed: _switchCamera,
              icon: const Icon(Icons.cameraswitch, size: 20),
            ),
          if (widget.enableSimulatorFallback) ...[
            const SizedBox(width: 6),
            IconButton.filledTonal(
              tooltip: _showSimulatorBar
                  ? 'Ẩn thanh mô phỏng'
                  : 'Hiện thanh mô phỏng 21 khớp',
              onPressed: () =>
                  setState(() => _showSimulatorBar = !_showSimulatorBar),
              icon: Icon(
                _showSimulatorBar ? Icons.keyboard_arrow_down : Icons.tune,
                size: 20,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSimulatorPanel(BuildContext context) {
    final codes = widget.targetTemplate != null
        ? {
            widget.targetTemplate!.maNhanDienAI,
            ...MaNhanDienAI.all,
          }.toList()
        : MaNhanDienAI.all;

    return Container(
      width: double.infinity,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final ma in codes)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ActionChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(ma, style: const TextStyle(fontSize: 12)),
                  onPressed: () => _simulateGesture(ma),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
