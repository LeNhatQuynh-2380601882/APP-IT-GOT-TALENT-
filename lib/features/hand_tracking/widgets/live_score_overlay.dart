import 'package:flutter/material.dart';

import '../models/gesture_template.dart';
import '../models/scoring_result.dart';

/// Lớp phủ chấm điểm gọn gàng trên camera (không che khuất bàn tay, không tràn khung):
/// - Khi luyện tập (`targetTemplate != null`): chỉ hiện huy hiệu điểm % & thanh giữ ở góc trên-trái,
///   và thanh gợi ý nhỏ ở đáy (chừa chỗ cho nút điều khiển camera).
/// - Khi giao tiếp (`targetTemplate == null`): hiện Top 3 dự đoán ở đáy.
class LiveScoreOverlay extends StatelessWidget {
  const LiveScoreOverlay({
    super.key,
    this.targetTemplate,
    this.scoreResult,
    this.holdProgress = 0.0,
    this.topPredictions = const [],
    this.compactHeader = false,
  });

  final GestureTemplate? targetTemplate;
  final TemplateScoreResult? scoreResult;
  final double holdProgress;
  final List<TemplateScoreResult> topPredictions;

  /// Khi true, chỉ hiện badge % gọn ở góc trên-trái (tiêu đề đã hiển thị ngoài camera).
  final bool compactHeader;

  @override
  Widget build(BuildContext context) {
    if (targetTemplate == null && topPredictions.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (targetTemplate != null)
            compactHeader
                ? _buildCompactScoreBadge()
                : _buildTemplateHeader(context),
          const Spacer(),
          if (targetTemplate != null && !compactHeader)
            _buildHintBanner(context)
          else if (targetTemplate == null && topPredictions.isNotEmpty)
            _buildTopPredictionsBar(context),
        ],
      ),
    );
  }

  Widget _buildCompactScoreBadge() {
    final pct = scoreResult?.percentage ?? 0;
    final isPassing = scoreResult?.isPassing ?? false;
    final badgeColor = isPassing
        ? const Color(0xFF16A34A)
        : (pct >= 60 ? const Color(0xFFD97706) : const Color(0xFF0F172A));

    return Align(
      alignment: Alignment.topLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: badgeColor.withValues(alpha: 0.88),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isPassing ? const Color(0xFF4ADE80) : Colors.white24,
            width: isPassing ? 2 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$pct%',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (holdProgress > 0.01) ...[
              const SizedBox(width: 10),
              SizedBox(
                width: 72,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: holdProgress.clamp(0.0, 1.0),
                    minHeight: 7,
                    backgroundColor: Colors.white24,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      Color(0xFF4ADE80),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTemplateHeader(BuildContext context) {
    final pct = scoreResult?.percentage ?? 0;
    final isPassing = scoreResult?.isPassing ?? false;
    final badgeColor = isPassing
        ? const Color(0xFF16A34A)
        : (pct >= 60 ? const Color(0xFFD97706) : const Color(0xFF1E293B));

    return Padding(
      padding: const EdgeInsets.only(right: 96),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isPassing ? const Color(0xFF4ADE80) : Colors.white24,
            width: isPassing ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    targetTemplate!.tenHienThi,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: badgeColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$pct%',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            if (holdProgress > 0.01) ...[
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: holdProgress.clamp(0.0, 1.0),
                  minHeight: 6,
                  backgroundColor: Colors.white24,
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    Color(0xFF4ADE80),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHintBanner(BuildContext context) {
    final isPassing = scoreResult?.isPassing ?? false;
    final hint = scoreResult?.primaryHint ??
        'Đưa bàn tay vào khung và khớp theo bóng khuôn mẫu';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isPassing
            ? const Color(0xFF15803D).withValues(alpha: 0.90)
            : Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(
            isPassing ? Icons.check_circle : Icons.tips_and_updates,
            color: isPassing ? Colors.white : const Color(0xFFFACC15),
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              hint,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopPredictionsBar(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.68),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          for (final pred in topPredictions.take(3))
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: pred.isPassing
                    ? const Color(0xFF16A34A)
                    : Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                '${pred.templateId}: ${pred.percentage}%',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
