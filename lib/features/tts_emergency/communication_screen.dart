import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/providers/app_settings_provider.dart';
import '../../core/providers/history_provider.dart';
import '../../core/widgets/responsive_layout.dart';
import '../hand_tracking/hand_camera_view.dart';
import 'gesture_communication_service.dart';
import 'quick_phrases_sheet.dart';

class CommunicationScreen extends StatefulWidget {
  const CommunicationScreen({super.key, this.service});

  final GestureCommunicationService? service;

  @override
  State<CommunicationScreen> createState() => _CommunicationScreenState();
}

class _CommunicationScreenState extends State<CommunicationScreen> {
  late final GestureCommunicationService _service =
      widget.service ?? GestureCommunicationService();

  String? _cauThoai;
  bool _laSOS = false;
  bool _dangXuLy = false;
  String? _loi;

  /// Chế độ Ghép câu: gom nhiều cử chỉ thành 1 câu hoàn chỉnh trước khi đọc.
  bool _sentenceMode = false;
  final List<String> _sentenceParts = [];

  String _currentLanguageCode() {
    try {
      final isEn = context.read<AppSettingsProvider>().isEnglish;
      return isEn ? 'en-US' : 'vi-VN';
    } catch (_) {
      return 'vi-VN';
    }
  }

  void _refreshHistoryIfAvailable() {
    try {
      context.read<HistoryProvider>().loadHistory();
    } catch (_) {}
  }

  Future<void> _onGestureDetected(String maNhanDienAI) async {
    setState(() {
      _dangXuLy = true;
      _loi = null;
    });
    try {
      final ketQua = await _service.handle(
        maNhanDienAI,
        languageCode: _currentLanguageCode(),
      );
      if (!mounted) return;
      if (ketQua != null) {
        HapticFeedback.mediumImpact();
        setState(() {
          if (_sentenceMode && !ketQua.daKichHoatSOS) {
            _sentenceParts.add(ketQua.cauThoai);
            _cauThoai = _sentenceParts.join(' • ');
            _laSOS = false;
          } else {
            _cauThoai = ketQua.cauThoai;
            _laSOS = ketQua.daKichHoatSOS;
          }
        });
        _refreshHistoryIfAvailable();
      }
    } catch (e) {
      debugPrint('Lỗi xử lý cử chỉ: $e');
      if (!mounted) return;
      setState(() => _loi = AppStrings.read(context).commError);
    } finally {
      if (mounted) {
        setState(() => _dangXuLy = false);
      }
    }
  }

  Future<void> _speakComposedSentence() async {
    if (_sentenceParts.isEmpty) return;
    final fullSentence = _sentenceParts.join('. ');
    setState(() {
      _dangXuLy = true;
      _loi = null;
    });
    try {
      final outcome = await _service.speakCustomPhrase(
        fullSentence,
        languageCode: _currentLanguageCode(),
      );
      if (!mounted) return;
      setState(() {
        _cauThoai = outcome.cauThoai;
        _laSOS = false;
      });
      _refreshHistoryIfAvailable();
    } catch (e) {
      debugPrint('Lỗi đọc câu ghép: $e');
    } finally {
      if (mounted) setState(() => _dangXuLy = false);
    }
  }

  Future<void> _openQuickPhrases() async {
    final strings = AppStrings.read(context);
    final selected = await showQuickPhrasesSheet(context);
    if (selected == null || !mounted) return;

    setState(() {
      _dangXuLy = true;
      _loi = null;
    });
    try {
      final outcome = await _service.speakCustomPhrase(
        selected.text(strings),
        isSos: selected.isSos,
        languageCode: _currentLanguageCode(),
      );
      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() {
        _cauThoai = outcome.cauThoai;
        _laSOS = outcome.daKichHoatSOS;
      });
      _refreshHistoryIfAvailable();
    } catch (e) {
      debugPrint('Lỗi phát câu thoại nhanh: $e');
    } finally {
      if (mounted) setState(() => _dangXuLy = false);
    }
  }

  Future<void> _openTwoWayListen() async {
    final isEn = _currentLanguageCode() == 'en-US';
    final received = await showTwoWayListenSheet(context);
    if (received == null || received.trim().isEmpty || !mounted) return;

    await _service.logIncomingMessage(received, isEnglish: isEn);
    if (!mounted) return;
    setState(() {
      _cauThoai = received.trim();
      _laSOS = false;
    });
    _refreshHistoryIfAvailable();
  }

  Future<void> _triggerQuickSos() async {
    setState(() {
      _dangXuLy = true;
      _loi = null;
    });
    try {
      final ketQua = await _service.triggerManualSos(
        languageCode: _currentLanguageCode(),
      );
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      setState(() {
        _cauThoai = ketQua.cauThoai;
        _laSOS = true;
      });
      _refreshHistoryIfAvailable();
    } catch (e) {
      debugPrint('Lỗi kích hoạt SOS nhanh: $e');
      if (!mounted) return;
      setState(() => _loi = AppStrings.read(context).commError);
    } finally {
      if (mounted) {
        setState(() => _dangXuLy = false);
      }
    }
  }

  Future<void> _stopSos() async {
    await _service.stopSos();
    if (!mounted) return;
    setState(() => _laSOS = false);
  }

  Future<void> _repeatSpeech() async {
    final text = _cauThoai;
    if (text == null || text.isEmpty) return;
    await _service.speakAgain(text, languageCode: _currentLanguageCode());
  }

  @override
  void dispose() {
    _service.stopSos();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final nenChu = _laSOS ? scheme.errorContainer : scheme.primaryContainer;
    final mauChu = _laSOS ? scheme.onErrorContainer : scheme.onPrimaryContainer;
    final isTablet = isTabletLayout(context);

    final cameraWidget = HandCameraView(onGestureDetected: _onGestureDetected);
    final speechPanel = _buildSpeechPanel(
      context,
      strings: strings,
      nenChu: nenChu,
      mauChu: mauChu,
      expanded: isTablet,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.commTitle),
        actions: [
          IconButton(
            tooltip: strings.t('Nghe người đối diện (2 chiều)', 'Listen (Two-Way)'),
            icon: const Icon(Icons.hearing),
            onPressed: _openTwoWayListen,
          ),
          IconButton(
            tooltip: strings.t('Câu thoại nhanh', 'Quick Phrases'),
            icon: const Icon(Icons.chat_bubble_outline),
            onPressed: _openQuickPhrases,
          ),
          const QuickSettingsActions(),
        ],
      ),
      body: isTablet
          ? Row(
              children: [
                Expanded(flex: 3, child: cameraWidget),
                Expanded(flex: 2, child: speechPanel),
              ],
            )
          : Column(
              children: [
                Expanded(child: cameraWidget),
                speechPanel,
              ],
            ),
    );
  }

  Widget _buildSpeechPanel(
    BuildContext context, {
    required AppStrings strings,
    required Color nenChu,
    required Color mauChu,
    required bool expanded,
  }) {
    final displayText = _cauThoai ?? strings.commPrompt;
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        height: expanded ? double.infinity : null,
        color: nenChu,
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        child: Column(
          mainAxisAlignment:
              expanded ? MainAxisAlignment.center : MainAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Hàng 1: Công cụ 2 chiều & chế độ Ghép câu (1 hàng cuộn ngang cố định)
            SizedBox(
              height: 40,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    FilterChip(
                      visualDensity: VisualDensity.compact,
                      avatar: const Icon(Icons.short_text, size: 16),
                      label: Text(
                        strings.t('Ghép câu', 'Sentence'),
                        style: const TextStyle(fontSize: 13),
                      ),
                      selected: _sentenceMode,
                      onSelected: (val) => setState(() {
                        _sentenceMode = val;
                        if (!val) _sentenceParts.clear();
                      }),
                    ),
                    const SizedBox(width: 6),
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      avatar: const Icon(Icons.chat_bubble_outline, size: 16),
                      label: Text(
                        strings.t('Câu nhanh', 'Quick'),
                        style: const TextStyle(fontSize: 13),
                      ),
                      onPressed: _openQuickPhrases,
                    ),
                    const SizedBox(width: 6),
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      avatar: const Icon(Icons.mic, size: 16),
                      label: Text(
                        strings.t('Nghe 2 chiều', 'Listen'),
                        style: const TextStyle(fontSize: 13),
                      ),
                      onPressed: _openTwoWayListen,
                    ),
                  ],
                ),
              ),
            ),

            // Hàng 2 (tùy chọn): Chuỗi từ ghép cuộn ngang gọn gàng, không bao giờ đè nút bên dưới
            if (_sentenceMode && _sentenceParts.isNotEmpty) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _sentenceParts.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (context, i) {
                    return InputChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        _sentenceParts[i],
                        style: const TextStyle(fontSize: 13),
                      ),
                      onDeleted: () => setState(() {
                        _sentenceParts.removeAt(i);
                        _cauThoai = _sentenceParts.isEmpty
                            ? null
                            : _sentenceParts.join(' • ');
                      }),
                    );
                  },
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 42),
                      ),
                      onPressed: _dangXuLy ? null : _speakComposedSentence,
                      icon: const Icon(Icons.record_voice_over, size: 18),
                      label: Text(
                        strings.t('Đọc cả câu', 'Speak Sentence'),
                        style: const TextStyle(fontSize: 14),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 42),
                    ),
                    onPressed: () => setState(() {
                      _sentenceParts.clear();
                      _cauThoai = null;
                    }),
                    icon: const Icon(Icons.clear_all, size: 18),
                    label: Text(
                      strings.t('Xóa', 'Clear'),
                      style: const TextStyle(fontSize: 14),
                    ),
                  ),
                ],
              ),
            ],

            const SizedBox(height: 8),
            if (_laSOS) ...[
              Center(
                child: Chip(
                  avatar: const Icon(Icons.warning_amber, color: Colors.white),
                  label: Text(
                    strings.commSosActive,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  backgroundColor: const Color(0xFFDC2626),
                ),
              ),
              const SizedBox(height: 6),
            ],

            // Khung hiển thị câu thoại rõ ràng, không đè lên nút
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .surface
                    .withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_dangXuLy) ...[
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Text(
                      displayText,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            color: mauChu,
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ),
                ],
              ),
            ),

            if (_loi != null) ...[
              const SizedBox(height: 4),
              Text(
                _loi!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
              ),
            ],
            const SizedBox(height: 10),
            if (_laSOS)
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _stopSos,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFDC2626),
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.notifications_off),
                  label: Text(strings.commStopSosBtn),
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _cauThoai == null ? null : _repeatSpeech,
                      icon: const Icon(Icons.volume_up),
                      label: Text(
                        strings.commRepeatBtn,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _dangXuLy ? null : _triggerQuickSos,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFDC2626),
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.warning_amber),
                      label: Text(
                        strings.commQuickSosBtn,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
