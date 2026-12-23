import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_settings_provider.dart';
import '../../core/session/session.dart';
import '../../core/widgets/responsive_layout.dart';
import '../hand_tracking/data/default_gesture_templates.dart';
import '../hand_tracking/hand_camera_view.dart';
import '../hand_tracking/models/gesture_template.dart';
import '../hand_tracking/models/scoring_result.dart';
import '../tts_emergency/tts_service.dart';
import 'sign_illustration_widget.dart';

/// Màn hình thứ 6: Chi tiết ký hiệu trong Từ điển.
class SignDetailScreen extends StatefulWidget {
  const SignDetailScreen({
    super.key,
    required this.kyHieu,
    required this.buocThucHien,
    required this.tenChuDe,
  });

  final KyHieu kyHieu;
  final List<BuocThucHien> buocThucHien;
  final String tenChuDe;

  @override
  State<SignDetailScreen> createState() => _SignDetailScreenState();
}

class _SignDetailScreenState extends State<SignDetailScreen> {
  bool _speaking = false;

  Future<void> _speakSample() async {
    setState(() => _speaking = true);
    String languageCode = 'vi-VN';
    try {
      if (context.read<AppSettingsProvider>().isEnglish) {
        languageCode = 'en-US';
      }
    } catch (_) {}
    try {
      await TtsService.instance.speak(
        widget.kyHieu.yNghiaMacDinh,
        speechRate: Session.instance.currentUser?.tocDoDocTTS ?? 0.5,
        languageCode: languageCode,
      );
    } catch (e) {
      debugPrint('Phát âm mẫu thất bại: $e');
    } finally {
      if (mounted) setState(() => _speaking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final isTablet = isTabletLayout(context);
    final template = widget.kyHieu.maNhanDienAI != null
        ? DefaultGestureTemplates.byId[widget.kyHieu.maNhanDienAI!]
        : null;

    final visual = Container(
      height: isTablet ? 280 : 210,
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: SignIllustrationWidget(
        kyHieu: widget.kyHieu,
        template: template,
      ),
    );

    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Chip(label: Text(widget.tenChuDe)),
            if (widget.kyHieu.mucDoKhanCap)
              Chip(
                avatar: const Icon(
                  Icons.warning_amber,
                  size: 18,
                  color: Colors.white,
                ),
                label: Text(
                  strings.dictEmergencyBadge,
                  style: const TextStyle(color: Colors.white),
                ),
                backgroundColor: const Color(0xFFDC2626),
              ),
            if (widget.kyHieu.maNhanDienAI != null)
              Chip(
                avatar: const Icon(Icons.videocam, size: 18),
                label: Text('AI: ${widget.kyHieu.maNhanDienAI}'),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          widget.kyHieu.yNghiaMacDinh,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _speaking ? null : _speakSample,
            icon: _speaking
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.volume_up),
            label: Text(strings.dictSpeakSample),
          ),
        ),
        if (template != null) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => _SingleSignPracticePage(
                      kyHieu: widget.kyHieu,
                      template: template,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.videocam),
              label: Text(
                strings.t(
                  'Thực hành cử chỉ này với Camera',
                  'Practice this gesture with Camera',
                ),
              ),
            ),
          ),
        ],
        if (widget.kyHieu.giaiThichTamLy != null &&
            widget.kyHieu.giaiThichTamLy!.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(
            strings.dictPsychologyTitle,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            widget.kyHieu.giaiThichTamLy!,
            style: theme.textTheme.bodyLarge,
          ),
        ],
        if (widget.buocThucHien.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(
            strings.dictStepsTitle,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          for (final step in widget.buocThucHien)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 14,
                    child: Text('${step.soThuTuBuoc}'),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      step.noiDungHuongDan,
                      style: theme.textTheme.bodyLarge,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ],
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.kyHieu.tenKyHieu),
        actions: const [QuickSettingsActions()],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: isTablet
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 2, child: visual),
                  const SizedBox(width: 24),
                  Expanded(flex: 3, child: details),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  visual,
                  const SizedBox(height: 16),
                  details,
                ],
              ),
      ),
    );
  }
}

class _SingleSignPracticePage extends StatefulWidget {
  const _SingleSignPracticePage({
    required this.kyHieu,
    required this.template,
  });

  final KyHieu kyHieu;
  final GestureTemplate template;

  @override
  State<_SingleSignPracticePage> createState() =>
      _SingleSignPracticePageState();
}

class _SingleSignPracticePageState extends State<_SingleSignPracticePage> {
  TemplateScoreResult? _score;
  bool _passed = false;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${strings.t('Thực hành', 'Practice')}: ${widget.kyHieu.tenKyHieu}',
        ),
      ),
      body: Column(
        children: [
          if (_passed)
            Container(
              width: double.infinity,
              color: const Color(0xFF16A34A),
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              child: Text(
                strings.t(
                  'Tuyệt vời! Bạn đã thực hiện đúng cử chỉ (${_score?.percentage ?? 100}%).',
                  'Great job! You matched the gesture (${_score?.percentage ?? 100}%).',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: HandCameraView(
                targetTemplate: widget.template,
                onGestureDetected: (_) {},
                onScoreChanged: (res) {
                  if (mounted) setState(() => _score = res);
                },
                onTemplatePassed: (res) {
                  if (mounted) {
                    setState(() {
                      _score = res;
                      _passed = true;
                    });
                  }
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
