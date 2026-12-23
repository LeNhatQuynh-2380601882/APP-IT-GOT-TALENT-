import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import 'speech_listen_service.dart';

class QuickPhrase {
  const QuickPhrase({
    required this.vi,
    required this.en,
    required this.category,
    this.isSos = false,
  });

  final String vi;
  final String en;
  final String category;
  final bool isSos;

  String text(AppStrings strings) => strings.t(vi, en);
}

abstract final class DefaultQuickPhrases {
  static const List<QuickPhrase> all = [
    // Sinh hoạt hằng ngày
    QuickPhrase(
      vi: 'Xin chào, tôi là người khiếm thính. Vui lòng nói chậm giúp tôi.',
      en: 'Hello, I am deaf/hard of hearing. Please speak slowly.',
      category: 'daily',
    ),
    QuickPhrase(
      vi: 'Cảm ơn bạn rất nhiều!',
      en: 'Thank you very much!',
      category: 'daily',
    ),
    QuickPhrase(
      vi: 'Tôi cần uống nước.',
      en: 'I need some water.',
      category: 'daily',
    ),
    QuickPhrase(
      vi: 'Tôi đói bụng, tôi muốn ăn.',
      en: 'I am hungry, I would like to eat.',
      category: 'daily',
    ),
    QuickPhrase(
      vi: 'Bạn có thể viết ra giúp tôi được không?',
      en: 'Could you please write that down for me?',
      category: 'daily',
    ),
    // Y tế
    QuickPhrase(
      vi: 'Tôi cảm thấy không khỏe, hãy gọi bác sĩ.',
      en: 'I do not feel well, please call a doctor.',
      category: 'medical',
    ),
    QuickPhrase(
      vi: 'Tôi bị đau ngực / khó thở.',
      en: 'I have chest pain / shortness of breath.',
      category: 'medical',
    ),
    QuickPhrase(
      vi: 'Tôi cần thuốc của mình.',
      en: 'I need my medication.',
      category: 'medical',
    ),
    // Khẩn cấp
    QuickPhrase(
      vi: 'Khẩn cấp! Xin hãy giúp tôi ngay lập tức!',
      en: 'Emergency! Please help me immediately!',
      category: 'emergency',
      isSos: true,
    ),
    QuickPhrase(
      vi: 'Hãy gọi cấp cứu 115 hoặc người thân giúp tôi!',
      en: 'Please call emergency services or my family!',
      category: 'emergency',
      isSos: true,
    ),
  ];
}

/// Hiển thị bảng câu thoại nhanh 1 chạm theo chủ đề.
Future<QuickPhrase?> showQuickPhrasesSheet(BuildContext context) {
  return showModalBottomSheet<QuickPhrase>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => const _QuickPhrasesSheetBody(),
  );
}

class _QuickPhrasesSheetBody extends StatefulWidget {
  const _QuickPhrasesSheetBody();

  @override
  State<_QuickPhrasesSheetBody> createState() => _QuickPhrasesSheetBodyState();
}

class _QuickPhrasesSheetBodyState extends State<_QuickPhrasesSheetBody> {
  String _selectedCategory = 'all';

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final filtered = _selectedCategory == 'all'
        ? DefaultQuickPhrases.all
        : DefaultQuickPhrases.all
            .where((p) => p.category == _selectedCategory)
            .toList();

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Text(
                strings.t('Câu thoại nhanh 1 chạm', '1-Tap Quick Phrases'),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  _catChip(strings.t('Tất cả', 'All'), 'all'),
                  _catChip(strings.t('Sinh hoạt', 'Daily'), 'daily'),
                  _catChip(strings.t('Y tế', 'Medical'), 'medical'),
                  _catChip(strings.t('Khẩn cấp', 'Emergency'), 'emergency'),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                itemCount: filtered.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final phrase = filtered[index];
                  return Card(
                    color: phrase.isSos
                        ? theme.colorScheme.errorContainer
                        : null,
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: phrase.isSos
                            ? const Color(0xFFDC2626)
                            : theme.colorScheme.primaryContainer,
                        child: Icon(
                          phrase.isSos ? Icons.warning_amber : Icons.volume_up,
                          color: phrase.isSos
                              ? Colors.white
                              : theme.colorScheme.onPrimaryContainer,
                        ),
                      ),
                      title: Text(
                        phrase.text(strings),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onTap: () => Navigator.pop(context, phrase),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _catChip(String label, String key) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: _selectedCategory == key,
        onSelected: (_) => setState(() => _selectedCategory = key),
      ),
    );
  }
}

/// Hiển thị khung Nghe người đối diện (Speech-to-Text + gõ nhanh) chữ lớn tương phản cao.
Future<String?> showTwoWayListenSheet(
  BuildContext context, {
  SpeechListenService? listenService,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _TwoWayListenSheetBody(
      listenService: listenService ?? SpeechListenService(),
    ),
  );
}

class _TwoWayListenSheetBody extends StatefulWidget {
  const _TwoWayListenSheetBody({required this.listenService});

  final SpeechListenService listenService;

  @override
  State<_TwoWayListenSheetBody> createState() => _TwoWayListenSheetBodyState();
}

class _TwoWayListenSheetBodyState extends State<_TwoWayListenSheetBody> {
  final TextEditingController _manualCtrl = TextEditingController();
  String _transcript = '';
  bool _listening = false;
  String? _statusNote;

  @override
  void dispose() {
    widget.listenService.stop();
    _manualCtrl.dispose();
    super.dispose();
  }

  Future<void> _toggleListen(AppStrings strings) async {
    if (_listening) {
      await widget.listenService.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }

    setState(() => _statusNote = null);
    final ok = await widget.listenService.initialize(
      onStatus: (status) {
        if (!mounted) return;
        if (status == 'done' || status == 'notListening') {
          setState(() => _listening = false);
        }
      },
      onError: (err) {
        if (!mounted) return;
        setState(() {
          _listening = false;
          _statusNote = strings.t(
            'Không nhận được giọng nói ($err). Bạn có thể nhập chữ bên dưới.',
            'Speech recognition error ($err). You can type below instead.',
          );
        });
      },
    );

    if (!mounted) return;
    if (!ok) {
      setState(() {
        _statusNote = strings.t(
          'Thiết bị chưa hỗ trợ micro/nhận diện giọng nói. Hãy gõ câu trả lời bên dưới.',
          'Speech recognition is unavailable on this device. Type a reply below.',
        );
      });
      return;
    }

    final started = await widget.listenService.startListening(
      localeId: strings.isEn ? 'en_US' : 'vi_VN',
      onResult: (words) {
        if (!mounted) return;
        setState(() => _transcript = words);
      },
    );
    if (mounted) {
      setState(() => _listening = started);
    }
  }

  void _applyManualText() {
    final text = _manualCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _transcript = text;
      _manualCtrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                strings.t(
                  'Nghe người đối diện (Giao tiếp 2 chiều)',
                  'Listen to Other Person (Two-Way)',
                ),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                constraints: const BoxConstraints(minHeight: 130),
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: theme.colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                alignment: Alignment.center,
                child: Text(
                  _transcript.isEmpty
                      ? strings.t(
                          'Nhấn nút Micro để người đối diện nói — phụ đề chữ lớn sẽ hiện tại đây.',
                          'Tap the Microphone for the other person to speak — large captions appear here.',
                        )
                      : _transcript,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: theme.colorScheme.onSecondaryContainer,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (_statusNote != null) ...[
                const SizedBox(height: 8),
                Text(
                  _statusNote!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () => _toggleListen(strings),
                style: FilledButton.styleFrom(
                  backgroundColor: _listening
                      ? const Color(0xFFDC2626)
                      : theme.colorScheme.primary,
                ),
                icon: Icon(_listening ? Icons.stop_circle : Icons.mic),
                label: Text(
                  _listening
                      ? strings.t('Đang nghe... Nhấn để dừng', 'Listening... Tap to stop')
                      : strings.t('Bắt đầu nghe (Micro)', 'Start Listening (Mic)'),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _manualCtrl,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _applyManualText(),
                      decoration: InputDecoration(
                        hintText: strings.t(
                          'Hoặc gõ lời nhắn cho người khiếm thính...',
                          'Or type a message to show in large text...',
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: strings.t('Hiển thị chữ lớn', 'Show large text'),
                    onPressed: _applyManualText,
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
              if (_transcript.isNotEmpty) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => Navigator.pop(context, _transcript),
                  icon: const Icon(Icons.save_alt),
                  label: Text(
                    strings.t('Lưu vào lịch sử & Đóng', 'Save to History & Close'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
