import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/models/models.dart';
import '../../core/providers/history_provider.dart';
import '../../core/widgets/responsive_layout.dart';

/// Màn hình Lịch sử sử dụng Provider (`HistoryProvider`):
/// - Tab 1: Lịch sử giao tiếp (`LICH_SU_GIAO_TIEP`), có lọc chỉ xem SOS.
/// - Tab 2: Lịch sử luyện tập (`KET_QUA_LUYEN_TAP`) từ trắc nghiệm & camera.
/// - Có đầy đủ trạng thái loading, xử lý lỗi kèm nút "Thử lại" và hỗ trợ tablet.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen>
    with SingleTickerProviderStateMixin {
  HistoryProvider? _localFallbackProvider;
  late final TabController _tabController = TabController(length: 2, vsync: this);

  HistoryProvider _resolveProvider(BuildContext context, {bool listen = true}) {
    try {
      return listen
          ? context.watch<HistoryProvider>()
          : context.read<HistoryProvider>();
    } catch (_) {
      return _localFallbackProvider ??= HistoryProvider();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _resolveProvider(context, listen: false).loadHistory();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _localFallbackProvider?.dispose();
    super.dispose();
  }

  String _formatDateTime(DateTime dt) {
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$hh:$min • $dd/$mm/${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final provider = _resolveProvider(context);

    Widget buildBody() {
      return Scaffold(
        appBar: AppBar(
          title: Text(strings.historyTitle),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: strings.retry,
              onPressed: provider.loadHistory,
            ),
            const QuickSettingsActions(),
          ],
          bottom: TabBar(
            controller: _tabController,
            tabs: [
              Tab(
                icon: const Icon(Icons.record_voice_over),
                text: strings.navCommunication,
              ),
              Tab(
                icon: const Icon(Icons.emoji_events),
                text: strings.navPractice,
              ),
            ],
          ),
        ),
        body: Column(
          children: [
            if (provider.errorMessage != null)
              ErrorRetryBanner(
                message: provider.errorMessage!,
                onRetry: provider.loadHistory,
              ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildCommunicationTab(context, provider, strings),
                  _buildPracticeTab(context, provider, strings),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (_localFallbackProvider != null) {
      return ListenableBuilder(
        listenable: _localFallbackProvider!,
        builder: (context, _) => buildBody(),
      );
    }
    return buildBody();
  }

  Widget _buildCommunicationTab(
    BuildContext context,
    HistoryProvider provider,
    AppStrings strings,
  ) {
    final theme = Theme.of(context);
    final isTablet = isTabletLayout(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              FilterChip(
                label: Text(strings.historyAll),
                selected: !provider.sosOnly,
                onSelected: (_) => provider.setSosOnly(false),
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: Text(strings.historySosOnly),
                avatar: const Icon(Icons.warning_amber, size: 18),
                selected: provider.sosOnly,
                onSelected: (_) => provider.setSosOnly(true),
              ),
            ],
          ),
        ),
        Expanded(
          child: provider.isLoading
              ? const Center(child: CircularProgressIndicator())
              : provider.commLogs.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          provider.sosOnly
                              ? strings.historyEmptySos
                              : strings.historyEmptyComm,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyLarge,
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: provider.loadHistory,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: isTablet ? 860 : double.infinity,
                          ),
                          child: ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: provider.commLogs.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final item = provider.commLogs[index];
                              final isSos = item.daKichHoatSOS;
                              return Card(
                                color: isSos
                                    ? theme.colorScheme.errorContainer
                                    : null,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: isSos
                                      ? BorderSide(
                                          color: theme.colorScheme.error,
                                          width: 1.5,
                                        )
                                      : BorderSide.none,
                                ),
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: isSos
                                        ? theme.colorScheme.error
                                        : theme.colorScheme.primaryContainer,
                                    child: Icon(
                                      isSos
                                          ? Icons.warning_amber
                                          : Icons.volume_up,
                                      color: isSos
                                          ? theme.colorScheme.onError
                                          : theme.colorScheme.onPrimaryContainer,
                                    ),
                                  ),
                                  title: Text(
                                    item.noiDungDaPhat,
                                    style:
                                        theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  subtitle: Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      _formatDateTime(item.thoiGianPhat),
                                    ),
                                  ),
                                  trailing: isSos
                                      ? Chip(
                                          label: Text(
                                            strings.sosLabel,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          backgroundColor:
                                              const Color(0xFFDC2626),
                                        )
                                      : null,
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
        ),
      ],
    );
  }

  Widget _buildPracticeTab(
    BuildContext context,
    HistoryProvider provider,
    AppStrings strings,
  ) {
    final theme = Theme.of(context);
    final isTablet = isTabletLayout(context);

    if (provider.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (provider.practiceLogs.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            strings.historyEmptyPractice,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge,
          ),
        ),
      );
    }

    final topicAcc = provider.accuracyByTopic;

    return RefreshIndicator(
      onRefresh: provider.loadHistory,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: isTablet ? 860 : double.infinity,
          ),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // --- Dashboard thống kê tiến độ & Streak ---
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.t('Tổng quan tiến độ', 'Progress Overview'),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _StatBadge(
                              icon: Icons.local_fire_department,
                              iconColor: const Color(0xFFEA580C),
                              value: '${provider.currentStreakDays}',
                              label: strings.t('Ngày liên tiếp', 'Day Streak'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _StatBadge(
                              icon: Icons.track_changes,
                              iconColor: const Color(0xFF16A34A),
                              value: '${provider.averageAccuracyPercent}%',
                              label: strings.t('Độ chính xác', 'Accuracy'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _StatBadge(
                              icon: Icons.emoji_events,
                              iconColor: theme.colorScheme.primary,
                              value: '${provider.totalPracticeSessions}',
                              label: strings.t('Phiên luyện', 'Sessions'),
                            ),
                          ),
                        ],
                      ),
                      if (topicAcc.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        const Divider(height: 1),
                        const SizedBox(height: 12),
                        for (final entry in topicAcc.entries) ...[
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  provider.topicNames[entry.key] ??
                                      'Chủ đề #${entry.key}',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                '${(entry.value * 100).round()}%',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          LinearProgressIndicator(
                            value: entry.value.clamp(0.0, 1.0),
                            minHeight: 8,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          const SizedBox(height: 10),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              // --- Bộ lọc Lịch sử Trắc nghiệm / Lịch sử Camera (gom Cơ bản + KVSL) ---
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: Text(
                        '${strings.historyAll} (${provider.practiceLogs.length})',
                      ),
                      selected:
                          provider.practiceFilter == PracticeHistoryFilter.all,
                      onSelected: (_) => provider
                          .setPracticeFilter(PracticeHistoryFilter.all),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      avatar: const Icon(Icons.quiz, size: 18),
                      label: Text(
                        '${strings.t('Trắc nghiệm', 'Quiz')} (${provider.quizPracticeCount})',
                      ),
                      selected:
                          provider.practiceFilter == PracticeHistoryFilter.quiz,
                      onSelected: (_) => provider
                          .setPracticeFilter(PracticeHistoryFilter.quiz),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      avatar: const Icon(Icons.videocam, size: 18),
                      label: Text(
                        '${strings.t('Luyện tập Camera', 'Camera Practice')} (${provider.cameraPracticeCount})',
                      ),
                      selected: provider.practiceFilter ==
                          PracticeHistoryFilter.camera,
                      onSelected: (_) => provider
                          .setPracticeFilter(PracticeHistoryFilter.camera),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (provider.filteredPracticeLogs.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
                  child: Text(
                    provider.practiceFilter == PracticeHistoryFilter.camera
                        ? strings.t(
                            'Chưa có lịch sử luyện tập Camera (Cơ bản & Mở rộng KVSL).',
                            'No Camera practice history yet (Core & Extended KVSL).',
                          )
                        : strings.t(
                            'Chưa có lịch sử trắc nghiệm nhận dạng ký hiệu.',
                            'No sign recognition quiz history yet.',
                          ),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge,
                  ),
                )
              else
                for (final item in provider.filteredPracticeLogs) ...[
                  _buildPracticeLogCard(theme, strings, provider, item),
                  const SizedBox(height: 10),
                ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPracticeLogCard(
    ThemeData theme,
    AppStrings strings,
    HistoryProvider provider,
    KetQuaLuyenTap item,
  ) {
    final percent = item.tongSoCau > 0
        ? ((item.soCauDung / item.tongSoCau) * 100).round()
        : 0;
    final topicName =
        provider.topicNames[item.maChuDe] ?? 'Chủ đề #${item.maChuDe}';
    final passed = percent >= 80;
    final modeLabel = item.isCameraPractice
        ? strings.t('Luyện tập Camera', 'Camera Practice')
        : strings.t('Trắc nghiệm ký hiệu', 'Sign Quiz');

    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: passed
              ? const Color(0xFFDCFCE7)
              : const Color(0xFFFEF3C7),
          child: Icon(
            item.isCameraPractice ? Icons.videocam : Icons.quiz,
            color: passed
                ? const Color(0xFF16A34A)
                : const Color(0xFFD97706),
          ),
        ),
        title: Text(
          topicName,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            '$modeLabel • ${item.soCauDung}/${item.tongSoCau} • '
            '${_formatDateTime(item.thoiGianHoanThanh)}',
          ),
        ),
        trailing: Chip(
          label: Text(
            '$percent%',
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          backgroundColor: passed
              ? const Color(0xFFDCFCE7)
              : const Color(0xFFFEF3C7),
        ),
      ),
    );
  }
}

class _StatBadge extends StatelessWidget {
  const _StatBadge({
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final Color iconColor;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(icon, color: iconColor, size: 22),
          const SizedBox(height: 4),
          Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
