import 'package:flutter/material.dart';

import '../models/hand_landmark.dart';
import '../models/scoring_result.dart';

/// Vẽ khung xương 21 điểm cho tối đa 2 bàn tay (42 khớp) trực tiếp đè lên camera,
/// tô màu xanh/vàng/đỏ theo độ chính xác từng ngón cho bàn tay chính.
class HandSkeletonPainter extends CustomPainter {
  const HandSkeletonPainter({
    this.landmarks = const [],
    this.hands = const [],
    this.primaryHandIndex = 0,
    this.scoreResult,
    this.mirrorX = true,
  });

  /// 21 điểm cho 1 bàn tay (giữ tương thích ngược nếu truyền trực tiếp).
  final List<HandPoint> landmarks;

  /// Danh sách 1 hoặc 2 bàn tay (mỗi bàn tay 21 điểm chuẩn hóa [0..1]).
  final List<List<HandPoint>> hands;

  /// Chỉ số bàn tay đang được chấm điểm chính (áp dụng `scoreResult`).
  final int primaryHandIndex;

  /// Nếu có kết quả chấm điểm theo khuôn, tô màu từng ngón theo mức độ chính xác.
  final TemplateScoreResult? scoreResult;

  /// Lật ngang cho camera trước.
  final bool mirrorX;

  List<List<HandPoint>> get _effectiveHands {
    if (hands.isNotEmpty) return hands;
    if (landmarks.length >= HandLandmarkIndex.count) return [landmarks];
    return const [];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final allHands = _effectiveHands;
    if (allHands.isEmpty) return;

    for (var h = 0; h < allHands.length; h++) {
      final pts = allHands[h];
      if (pts.length < HandLandmarkIndex.count) continue;
      final isPrimary = h == primaryHandIndex;
      _paintSingleHand(canvas, size, pts, isPrimary: isPrimary);
    }
  }

  void _paintSingleHand(
    Canvas canvas,
    Size size,
    List<HandPoint> pts, {
    required bool isPrimary,
  }) {
    Offset toOffset(HandPoint p) {
      final x = mirrorX ? (1.0 - p.x) * size.width : p.x * size.width;
      final y = p.y * size.height;
      return Offset(x, y);
    }

    // 1. Vẽ các đường nối khung xương
    for (final (startIdx, endIdx) in HandLandmarkIndex.connections) {
      final finger = HandLandmarkIndex.fingerOfConnection(startIdx, endIdx);
      final color = _colorForFinger(finger, isPrimary: isPrimary);
      final paint = Paint()
        ..color = color
        ..strokeWidth = isPrimary ? 4.0 : 3.5
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;

      canvas.drawLine(
        toOffset(pts[startIdx]),
        toOffset(pts[endIdx]),
        paint,
      );
    }

    // 2. Vẽ 21 điểm khớp
    final borderPaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    for (var i = 0; i < HandLandmarkIndex.count; i++) {
      final pos = toOffset(pts[i]);
      final finger = HandLandmarkIndex.fingerOfLandmark(i);
      final isTip = i == 4 || i == 8 || i == 12 || i == 16 || i == 20;
      final radius = isTip ? 6.5 : (i == 0 ? 7.0 : 4.5);

      final fillPaint = Paint()
        ..color = _colorForFinger(finger, isPrimary: isPrimary)
        ..style = PaintingStyle.fill;

      canvas.drawCircle(pos, radius, fillPaint);
      canvas.drawCircle(pos, radius, borderPaint);
    }
  }

  Color _colorForFinger(FingerType? finger, {required bool isPrimary}) {
    if (!isPrimary) {
      // Bàn tay thứ 2 vẽ màu xanh ngọc sáng nổi bật, dễ phân biệt với bàn tay chính
      return finger == null ? const Color(0xFF0EA5E9) : const Color(0xFF22D3EE);
    }
    final result = scoreResult;
    if (result == null) {
      // Chế độ Giao tiếp (màu sáng tương phản cao)
      return finger == null ? const Color(0xFF38BDF8) : const Color(0xFFA3E635);
    }
    if (finger == null) {
      return result.isPassing
          ? const Color(0xFF22C55E)
          : const Color(0xFF38BDF8);
    }
    final fb = result.fingerFeedbacks[finger];
    if (fb == null) return const Color(0xFF38BDF8);
    if (fb.isCorrect) return const Color(0xFF22C55E); // Xanh lá: đạt
    if (fb.score >= 0.55) return const Color(0xFFF59E0B); // Vàng: gần đạt
    return const Color(0xFFEF4444); // Đỏ: cần chỉnh
  }

  @override
  bool shouldRepaint(covariant HandSkeletonPainter oldDelegate) {
    return oldDelegate.landmarks != landmarks ||
        oldDelegate.hands != hands ||
        oldDelegate.primaryHandIndex != primaryHandIndex ||
        oldDelegate.scoreResult != scoreResult ||
        oldDelegate.mirrorX != mirrorX;
  }
}
