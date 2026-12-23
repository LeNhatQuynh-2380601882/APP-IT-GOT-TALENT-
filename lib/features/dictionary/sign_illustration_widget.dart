import 'package:flutter/material.dart';

import '../../core/models/models.dart';
import '../hand_tracking/models/gesture_template.dart';
import '../hand_tracking/widgets/template_guide_painter.dart';

/// Khung minh họa thống nhất cho mọi ký hiệu:
/// - Nếu có khuôn 21 khớp AI -> vẽ khung xương trực tiếp bằng [TemplateGuidePainter].
/// - Nếu không có ảnh PNG trong assets -> hiển thị thẻ minh họa vector giàu ngữ cảnh
///   theo chủ đề (không bị lỗi mất ảnh hay icon trống).
class SignIllustrationWidget extends StatelessWidget {
  const SignIllustrationWidget({
    super.key,
    required this.kyHieu,
    this.template,
    this.revealTitle = true,
  });

  final KyHieu? kyHieu;
  final GestureTemplate? template;
  final bool revealTitle;

  @override
  Widget build(BuildContext context) {
    if (template != null) {
      return CustomPaint(painter: TemplateGuidePainter(template: template!));
    }

    final sign = kyHieu;
    final palette = _topicPalette(sign?.maChuDe ?? 1, sign?.mucDoKhanCap ?? false);
    final icon = _iconForSign(sign);

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: palette,
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            right: -24,
            top: -24,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.16),
                ),
                child: Icon(icon, size: 52, color: Colors.white),
              ),
              if (revealTitle && sign != null) ...[
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    sign.tenKyHieu,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  List<Color> _topicPalette(int topicId, bool isEmergency) {
    if (isEmergency || topicId == 2) {
      return const [Color(0xFF991B1B), Color(0xFFDC2626)];
    }
    switch (topicId) {
      case 1:
        return const [Color(0xFF0C4A6E), Color(0xFF0284C7)];
      case 3:
        return const [Color(0xFF115E59), Color(0xFF0D9488)];
      case 4:
        return const [Color(0xFF3730A3), Color(0xFF6366F1)];
      default:
        return const [Color(0xFF0F172A), Color(0xFF1E293B)];
    }
  }

  IconData _iconForSign(KyHieu? sign) {
    if (sign == null) return Icons.sign_language;
    if (sign.mucDoKhanCap) return Icons.warning_amber_rounded;
    final name = sign.tenKyHieu.toLowerCase();
    if (name.contains('chữ cái')) return Icons.abc;
    if (name.contains('đau') || name.contains('y tế') || name.contains('thuốc')) {
      return Icons.medical_services_outlined;
    }
    if (name.contains('mắt') || name.contains('nhìn')) {
      return Icons.visibility_outlined;
    }
    if (name.contains('cười') || name.contains('vui')) {
      return Icons.sentiment_satisfied_alt;
    }
    if (name.contains('gật') || name.contains('đồng ý')) {
      return Icons.thumb_up_alt_outlined;
    }
    if (name.contains('khoanh tay') || name.contains('phòng thủ')) {
      return Icons.accessibility_new;
    }
    return Icons.sign_language;
  }
}
