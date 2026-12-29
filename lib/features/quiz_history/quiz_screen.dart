import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/database/database_helper.dart';
import '../../core/database/seed_data.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/models/models.dart';
import '../../core/providers/history_provider.dart';
import '../../core/session/session.dart';
import '../../core/widgets/responsive_layout.dart';
import '../dictionary/sign_illustration_widget.dart';
import '../hand_tracking/data/default_gesture_templates.dart';
import '../hand_tracking/hand_camera_view.dart';
import '../hand_tracking/models/gesture_template.dart';
import '../hand_tracking/models/hand_landmark.dart';
import '../hand_tracking/models/scoring_result.dart';

enum _PracticeMode { none, cameraPractice, imageQuiz }

/// Màn hình Luyện tập:
/// - Trắc nghiệm nhận diện ký hiệu (`IMAGE_QUIZ`) đọc từ `CAU_HOI_QUIZ`.
/// - Thực hành cử chỉ trực tiếp trước camera (`CAMERA_PRACTICE`) dựa trên
///   khuôn khung xương cố định sẵn (cải cách từ luồng luyện tập KVSL).
class QuizScreen extends StatefulWidget {
  const QuizScreen({super.key});

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  static final List<GestureTemplate> _coreTemplates = [
    DefaultGestureTemplates.oneFinger,
    DefaultGestureTemplates.twoFingers,
    DefaultGestureTemplates.threeFingers,
    DefaultGestureTemplates.openPalm,
    DefaultGestureTemplates.fist,
  ];

  static final List<GestureTemplate> _extendedTemplates = [
    DefaultGestureTemplates.fourFingers,
    DefaultGestureTemplates.thumbUp,
    DefaultGestureTemplates.okSign,
    DefaultGestureTemplates.letterL,
    DefaultGestureTemplates.iLoveYou,
    DefaultGestureTemplates.callMe,
    DefaultGestureTemplates.pinkyOnly,
  ];

  _PracticeMode _mode = _PracticeMode.none;
  /// Số câu đã làm / làm đúng của phiên hiện tại, tách theo MaChuDe.
  final Map<int, int> _totalByTopic = {};
  final Map<int, int> _correctByTopic = {};
  bool _completed = false;

  // --- Trạng thái CAMERA_PRACTICE ---
  List<GestureTemplate> _cameraSession = const [];
  int _currentIndex = 0;
  int _passedCount = 0;
  int _bestScoreSum = 0;
  int _currentBestScore = 0;
  bool _showingSuccessBanner = false;
  TemplateScoreResult? _liveScore;
  Timer? _advanceTimer;

  // --- Trạng thái IMAGE_QUIZ ---
  List<CauHoiQuiz> _quizQuestions = const [];
  Map<int, KyHieu> _kyHieuById = const {};
  String? _selectedAnswer;
  bool _loadingQuiz = false;

  void _resetTopicStats() {
    _totalByTopic.clear();
    _correctByTopic.clear();
  }

  void _recordAnswer(int topicId, bool correct) {
    _totalByTopic[topicId] = (_totalByTopic[topicId] ?? 0) + 1;
    _correctByTopic[topicId] =
        (_correctByTopic[topicId] ?? 0) + (correct ? 1 : 0);
  }

  int _topicOfTemplate(GestureTemplate template) {
    for (final item in SeedData.kyHieu) {
      if (item.maNhanDienAI == template.maNhanDienAI) return item.maChuDe;
    }
    return 1;
  }

  void _startCameraSession(List<GestureTemplate> templates) {
    _advanceTimer?.cancel();
    _resetTopicStats();
    setState(() {
      _mode = _PracticeMode.cameraPractice;
      // Yêu cầu ký hiệu theo thứ tự ngẫu nhiên.
      _cameraSession = List.of(templates)..shuffle();
      _currentIndex = 0;
      _passedCount = 0;
      _bestScoreSum = 0;
      _currentBestScore = 0;
      _completed = false;
      _showingSuccessBanner = false;
      _liveScore = null;
    });
  }

  Future<void> _startImageQuiz() async {
    _advanceTimer?.cancel();
    setState(() => _loadingQuiz = true);

    List<CauHoiQuiz> questions = const [];
    final kyHieuMap = <int, KyHieu>{};

    try {
      final db = await DatabaseHelper.instance.database;
      final qRows = await db.query(
        TenBang.cauHoiQuiz,
        where: 'LoaiCauHoi = ?',
        whereArgs: [LoaiCauHoi.imageQuiz],
        orderBy: 'MaCauHoi ASC',
      );
      questions = qRows.map(CauHoiQuiz.fromMap).toList();

      final kRows = await db.query(TenBang.kyHieu);
      for (final row in kRows) {
        final item = KyHieu.fromMap(row);
        if (item.maKyHieu != null) {
          kyHieuMap[item.maKyHieu!] = item;
        }
      }
    } catch (e) {
      debugPrint('Đọc CAU_HOI_QUIZ từ SQLite thất bại, dùng SeedData: $e');
    }

    if (questions.isEmpty) {
      questions = SeedData.cauHoiQuiz
          .where((q) => q.loaiCauHoi == LoaiCauHoi.imageQuiz)
          .toList();
    }
    if (kyHieuMap.isEmpty) {
      for (final item in SeedData.kyHieu) {
        if (item.maKyHieu != null) {
          kyHieuMap[item.maKyHieu!] = item;
        }
      }
    }

    if (!mounted) return;
    _resetTopicStats();
    setState(() {
      _loadingQuiz = false;
      _mode = _PracticeMode.imageQuiz;
      _quizQuestions = questions;
      _kyHieuById = kyHieuMap;
      _currentIndex = 0;
      _passedCount = 0;
      _selectedAnswer = null;
      _completed = false;
    });
  }

  void _exitSession() {
    _advanceTimer?.cancel();
    setState(() {
      _mode = _PracticeMode.none;
      _completed = false;
      _liveScore = null;
      _selectedAnswer = null;
    });
  }

  void _onScoreChanged(TemplateScoreResult result) {
    if (!mounted || _showingSuccessBanner) return;
    if (result.percentage > _currentBestScore) {
      _currentBestScore = result.percentage;
    }
    setState(() => _liveScore = result);
  }

  void _onTemplatePassed(TemplateScoreResult result) {
    if (!mounted || _showingSuccessBanner) return;
    final best = result.percentage > _currentBestScore
        ? result.percentage
        : _currentBestScore;
    _recordAnswer(_topicOfTemplate(_cameraSession[_currentIndex]), true);
    setState(() {
      _passedCount++;
      _bestScoreSum += best;
      _showingSuccessBanner = true;
      _liveScore = result;
    });

    _advanceTimer?.cancel();
    _advanceTimer = Timer(const Duration(milliseconds: 1400), () {
      if (!mounted) return;
      _goToNextCameraQuestion();
    });
  }

  void _skipCurrentCamera() {
    _advanceTimer?.cancel();
    _bestScoreSum += _currentBestScore;
    _recordAnswer(_topicOfTemplate(_cameraSession[_currentIndex]), false);
    _goToNextCameraQuestion();
  }

  Future<void> _goToNextCameraQuestion() async {
    if (_currentIndex + 1 >= _cameraSession.length) {
      setState(() {
        _completed = true;
        _showingSuccessBanner = false;
      });
      await _savePracticeResult();
      return;
    }

    setState(() {
      _currentIndex++;
      _currentBestScore = 0;
      _showingSuccessBanner = false;
      _liveScore = null;
    });
  }

  void _selectQuizOption(String optionLetter) {
    if (_selectedAnswer != null) return;
    final current = _quizQuestions[_currentIndex];
    final isCorrect =
        optionLetter.toUpperCase() == current.dapAnDung.toUpperCase();
    _recordAnswer(_kyHieuById[current.maKyHieu]?.maChuDe ?? 1, isCorrect);
    setState(() {
      _selectedAnswer = optionLetter;
      if (isCorrect) {
        _passedCount++;
      }
    });
  }

  Future<void> _goToNextQuizQuestion() async {
    if (_currentIndex + 1 >= _quizQuestions.length) {
      setState(() => _completed = true);
      await _savePracticeResult();
      return;
    }

    setState(() {
      _currentIndex++;
      _selectedAnswer = null;
    });
  }

  /// Mỗi chủ đề có trong phiên được lưu thành một dòng KET_QUA_LUYEN_TAP.
  Future<void> _savePracticeResult() async {
    try {
      final db = await DatabaseHelper.instance.database;
      final now = DateTime.now();
      final batch = db.batch();
      final practiceType = _mode == _PracticeMode.cameraPractice
          ? LoaiCauHoi.cameraPractice
          : LoaiCauHoi.imageQuiz;
      for (final entry in _totalByTopic.entries) {
        batch.insert(
          TenBang.ketQuaLuyenTap,
          KetQuaLuyenTap(
            maNguoiDung: Session.instance.currentUserId,
            maChuDe: entry.key,
            tongSoCau: entry.value,
            soCauDung: _correctByTopic[entry.key] ?? 0,
            thoiGianHoanThanh: now,
            loaiLuyenTap: practiceType,
          ).toMap(),
        );
      }
      await batch.commit(noResult: true);
      if (mounted) {
        try {
          context.read<HistoryProvider>().loadHistory();
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('Lưu kết quả luyện tập thất bại: $e');
    }
  }

  @override
  void dispose() {
    _advanceTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_mode == _PracticeMode.none) {
      return _buildModeSelection(context);
    }
    if (_completed) {
      final total = _mode == _PracticeMode.imageQuiz
          ? _quizQuestions.length
          : _cameraSession.length;
      return _buildCompletionScreen(context, total);
    }
    if (_mode == _PracticeMode.imageQuiz) {
      return _buildImageQuizSession(context);
    }
    return _buildCameraPracticeSession(context);
  }

  Widget _buildModeSelection(BuildContext context) {
    final theme = Theme.of(context);
    final strings = AppStrings.of(context);
    final isTablet = isTabletLayout(context);

    final cards = [
      _PracticeDeckCard(
        title: strings.quizCardTitle,
        subtitle: strings.quizCardDesc,
        icon: Icons.quiz,
        badgeText: strings.t('10 câu hỏi', '10 questions'),
        buttonLabel:
            _loadingQuiz ? strings.loading : strings.quizStartBtn,
        buttonIcon: Icons.play_arrow,
        onStart: _loadingQuiz ? null : _startImageQuiz,
      ),
      _PracticeDeckCard(
        title: strings.cameraCoreTitle,
        subtitle: strings.cameraCoreDesc,
        icon: Icons.pan_tool,
        badgeText: strings.t('5 khuôn mẫu', '5 templates'),
        buttonLabel: strings.cameraStartBtn,
        buttonIcon: Icons.videocam,
        onStart: () => _startCameraSession(_coreTemplates),
      ),
      _PracticeDeckCard(
        title: strings.cameraExtTitle,
        subtitle: strings.cameraExtDesc,
        icon: Icons.abc,
        badgeText: strings.t(
          '${_extendedTemplates.length} khuôn mẫu',
          '${_extendedTemplates.length} templates',
        ),
        buttonLabel: strings.cameraStartBtn,
        buttonIcon: Icons.videocam,
        onStart: () => _startCameraSession(_extendedTemplates),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.practiceTitle),
        actions: const [QuickSettingsActions()],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            strings.practiceChooseMode,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(strings.practiceSubtitle, style: theme.textTheme.bodyLarge),
          const SizedBox(height: 20),
          if (isTablet)
            Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (final card in cards)
                  SizedBox(width: 420, child: card),
              ],
            )
          else
            for (final card in cards) ...[
              card,
              const SizedBox(height: 16),
            ],
        ],
      ),
    );
  }

  Widget _buildImageQuizSession(BuildContext context) {
    final theme = Theme.of(context);
    final strings = AppStrings.of(context);
    final question = _quizQuestions[_currentIndex];
    final kyHieu = _kyHieuById[question.maKyHieu];
    final template = kyHieu?.maNhanDienAI != null
        ? DefaultGestureTemplates.byId[kyHieu!.maNhanDienAI!]
        : null;

    final options = <MapEntry<String, String>>[
      if (question.dapAnA != null) MapEntry('A', question.dapAnA!),
      if (question.dapAnB != null) MapEntry('B', question.dapAnB!),
      if (question.dapAnC != null) MapEntry('C', question.dapAnC!),
      if (question.dapAnD != null) MapEntry('D', question.dapAnD!),
    ];

    final answered = _selectedAnswer != null;
    final isCorrect = answered &&
        _selectedAnswer!.toUpperCase() == question.dapAnDung.toUpperCase();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${strings.t('Trắc nghiệm', 'Quiz')} (${_currentIndex + 1}/${_quizQuestions.length})',
        ),
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: strings.t('Thoát bài trắc nghiệm', 'Exit quiz'),
          onPressed: _exitSession,
        ),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Chip(
                label: Text('${strings.t('Đúng', 'Correct')}: $_passedCount'),
                avatar: const Icon(Icons.check_circle, size: 18),
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          LinearProgressIndicator(
            value: (_currentIndex + 1) / _quizQuestions.length,
            minHeight: 8,
            borderRadius: BorderRadius.circular(4),
          ),
          const SizedBox(height: 16),
          _QuizVisualCard(
            kyHieu: kyHieu,
            template: template,
            revealName: answered,
          ),
          const SizedBox(height: 16),
          Text(
            question.noiDungCauHoi,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 14),
          for (final entry in options)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _QuizOptionTile(
                letter: entry.key,
                text: entry.value,
                selectedLetter: _selectedAnswer,
                correctLetter: question.dapAnDung,
                onTap: () => _selectQuizOption(entry.key),
              ),
            ),
          if (answered) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isCorrect
                    ? const Color(0xFFDCFCE7)
                    : const Color(0xFFFEE2E2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isCorrect
                        ? strings.correct
                        : strings.t(
                            'Chưa đúng — Đáp án đúng là ${question.dapAnDung}.',
                            'Incorrect — The correct answer is ${question.dapAnDung}.',
                          ),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: isCorrect
                          ? const Color(0xFF166534)
                          : const Color(0xFF991B1B),
                    ),
                  ),
                  if (kyHieu?.giaiThichTamLy != null &&
                      kyHieu!.giaiThichTamLy!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      kyHieu.giaiThichTamLy!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _goToNextQuizQuestion,
                icon: Icon(
                  _currentIndex + 1 >= _quizQuestions.length
                      ? Icons.flag
                      : Icons.arrow_forward,
                ),
                label: Text(
                  _currentIndex + 1 >= _quizQuestions.length
                      ? strings.viewResult
                      : strings.nextQuestion,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCameraPracticeSession(BuildContext context) {
    final template = _cameraSession[_currentIndex];
    final theme = Theme.of(context);
    final strings = AppStrings.of(context);
    final isPassing = _liveScore?.isPassing ?? false;
    final hint = _liveScore?.primaryHint ??
        strings.t(
          'Đưa bàn tay vào khung và khớp theo bóng khuôn mẫu',
          'Place your hand inside the frame to match the outline',
        );

    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${strings.t('Thực hành', 'Practice')} (${_currentIndex + 1}/${_cameraSession.length})',
        ),
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: strings.t('Thoát phiên luyện tập', 'Exit practice session'),
          onPressed: _exitSession,
        ),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Chip(
                label: Text('${strings.t('Đạt', 'Passed')}: $_passedCount'),
                avatar: const Icon(Icons.check_circle, size: 18),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Thẻ thông tin cử chỉ cần làm (cố định trên đầu, không che camera)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            color: _showingSuccessBanner
                ? const Color(0xFF16A34A)
                : theme.colorScheme.surfaceContainerLow,
            child: _showingSuccessBanner
                ? Text(
                    strings.t(
                      'Chính xác! (${_liveScore?.percentage ?? 100}%) — Chuyển sang cử chỉ tiếp theo...',
                      'Correct! (${_liveScore?.percentage ?? 100}%) — Moving to next gesture...',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${strings.t('Khuôn mẫu', 'Target')}: ${template.tenHienThi}',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        template.moTaNgan,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
          ),
          // Khung Camera duy nhất, cố định Key để không bao giờ khởi tạo lặp khi chuyển câu
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
              child: HandCameraView(
                key: const ValueKey('practice_hand_camera'),
                targetTemplate: template,
                compactOverlay: true,
                onGestureDetected: (_) {},
                onScoreChanged: _onScoreChanged,
                onTemplatePassed: _onTemplatePassed,
              ),
            ),
          ),
          // Thanh gợi ý chỉnh ngón tay gọn rõ bên dưới camera
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isPassing
                    ? const Color(0xFFDCFCE7)
                    : theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(
                    isPassing ? Icons.check_circle : Icons.tips_and_updates,
                    size: 18,
                    color: isPassing
                        ? const Color(0xFF16A34A)
                        : const Color(0xFFD97706),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      hint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          _buildFingerStatusStrip(theme),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _showingSuccessBanner ? null : _skipCurrentCamera,
                icon: const Icon(Icons.skip_next),
                label: Text(strings.skip),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFingerStatusStrip(ThemeData theme) {
    final feedbacks = _liveScore?.fingerFeedbacks;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        alignment: WrapAlignment.center,
        children: [
          for (final finger in FingerType.values)
            _FingerChip(
              label: finger.tenTiengViet.replaceFirst('Ngón ', ''),
              feedback: feedbacks?[finger],
            ),
        ],
      ),
    );
  }

  Widget _buildCompletionScreen(BuildContext context, int total) {
    final isQuiz = _mode == _PracticeMode.imageQuiz;
    final avgScore = total > 0 ? (_bestScoreSum / total).round() : 0;
    final percent = total > 0 ? ((_passedCount / total) * 100).round() : 0;
    final theme = Theme.of(context);
    final strings = AppStrings.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.t('Kết quả luyện tập', 'Practice Results')),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.emoji_events,
                size: 72,
                color: Color(0xFF16A34A),
              ),
              const SizedBox(height: 16),
              Text(
                isQuiz
                    ? strings.t(
                        'Hoàn thành bài trắc nghiệm!',
                        'Quiz Completed!',
                      )
                    : strings.t(
                        'Hoàn thành phiên luyện tập!',
                        'Practice Session Completed!',
                      ),
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                isQuiz
                    ? strings.t(
                        'Số câu trả lời đúng: $_passedCount / $total ($percent%)',
                        'Correct answers: $_passedCount / $total ($percent%)',
                      )
                    : strings.t(
                        'Số cử chỉ đạt chuẩn: $_passedCount / $total\n'
                            'Độ khớp khuôn trung bình: $avgScore%',
                        'Passed gestures: $_passedCount / $total\n'
                            'Average template match: $avgScore%',
                      ),
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: () {
                  if (isQuiz) {
                    _startImageQuiz();
                  } else {
                    _startCameraSession(
                      _cameraSession.isEmpty ? _coreTemplates : _cameraSession,
                    );
                  }
                },
                icon: const Icon(Icons.replay),
                label: Text(strings.practiceAgain),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _exitSession,
                child: Text(strings.chooseAnotherMode),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuizVisualCard extends StatelessWidget {
  const _QuizVisualCard({
    required this.kyHieu,
    required this.template,
    required this.revealName,
  });

  final KyHieu? kyHieu;
  final GestureTemplate? template;

  /// Chỉ hiện tên ký hiệu sau khi đã trả lời, tránh lộ đáp án.
  final bool revealName;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 180,
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          SignIllustrationWidget(
            kyHieu: kyHieu,
            template: template,
            revealTitle: revealName,
          ),
          if (kyHieu != null && revealName && template != null)
            Positioned(
              left: 12,
              bottom: 10,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  kyHieu!.tenKyHieu,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _QuizOptionTile extends StatelessWidget {
  const _QuizOptionTile({
    required this.letter,
    required this.text,
    required this.selectedLetter,
    required this.correctLetter,
    required this.onTap,
  });

  final String letter;
  final String text;
  final String? selectedLetter;
  final String correctLetter;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final answered = selectedLetter != null;
    final isSelected = selectedLetter?.toUpperCase() == letter.toUpperCase();
    final isCorrect = correctLetter.toUpperCase() == letter.toUpperCase();

    Color? bgColor;
    Color borderColor = Colors.grey.shade400;
    if (answered) {
      if (isCorrect) {
        bgColor = const Color(0xFFDCFCE7);
        borderColor = const Color(0xFF16A34A);
      } else if (isSelected) {
        bgColor = const Color(0xFFFEE2E2);
        borderColor = const Color(0xFFDC2626);
      }
    }

    return Material(
      color: bgColor ?? Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: answered ? null : onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor, width: 1.5),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 15,
                backgroundColor: borderColor.withValues(alpha: 0.2),
                child: Text(
                  letter,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: bgColor == null ? null : Colors.black87,
                      ),
                ),
              ),
              if (answered && isCorrect)
                const Icon(Icons.check_circle, color: Color(0xFF16A34A))
              else if (answered && isSelected)
                const Icon(Icons.cancel, color: Color(0xFFDC2626)),
            ],
          ),
        ),
      ),
    );
  }
}

class _PracticeDeckCard extends StatelessWidget {
  const _PracticeDeckCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.badgeText,
    required this.buttonLabel,
    required this.buttonIcon,
    required this.onStart,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final String badgeText;
  final String buttonLabel;
  final IconData buttonIcon;
  final VoidCallback? onStart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 32, color: theme.colorScheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Chip(label: Text(badgeText)),
              ],
            ),
            const SizedBox(height: 10),
            Text(subtitle, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: onStart,
                icon: Icon(buttonIcon),
                label: Text(buttonLabel),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FingerChip extends StatelessWidget {
  const _FingerChip({required this.label, required this.feedback});

  final String label;
  final FingerFeedback? feedback;

  @override
  Widget build(BuildContext context) {
    final fb = feedback;
    final Color bg;
    final IconData icon;
    if (fb == null) {
      bg = Colors.grey.shade200;
      icon = Icons.circle_outlined;
    } else if (fb.isCorrect) {
      bg = const Color(0xFFDCFCE7);
      icon = Icons.check_circle;
    } else if (fb.score >= 0.55) {
      bg = const Color(0xFFFEF3C7);
      icon = Icons.adjust;
    } else {
      bg = const Color(0xFFFEE2E2);
      icon = Icons.error_outline;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.black87),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
        ],
      ),
    );
  }
}
