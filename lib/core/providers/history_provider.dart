import 'package:flutter/foundation.dart';

import '../database/database_helper.dart';
import '../database/seed_data.dart';
import '../models/models.dart';
import '../session/session.dart';

enum PracticeHistoryFilter { all, quiz, camera }

/// Provider quản lý trạng thái Lịch sử giao tiếp & Luyện tập
/// (gồm trạng thái loading, xử lý lỗi, bộ lọc SOS và bộ lọc Trắc nghiệm / Camera).
class HistoryProvider extends ChangeNotifier {
  bool _isLoading = false;
  bool _sosOnly = false;
  PracticeHistoryFilter _practiceFilter = PracticeHistoryFilter.all;
  String? _errorMessage;
  List<LichSuGiaoTiep> _commLogs = const [];
  List<KetQuaLuyenTap> _practiceLogs = const [];
  Map<int, String> _topicNames = {
    for (final c in SeedData.chuDe)
      if (c.maChuDe != null) c.maChuDe!: c.tenChuDe,
  };

  bool get isLoading => _isLoading;
  bool get sosOnly => _sosOnly;
  PracticeHistoryFilter get practiceFilter => _practiceFilter;
  String? get errorMessage => _errorMessage;
  List<LichSuGiaoTiep> get commLogs => _commLogs;
  List<KetQuaLuyenTap> get practiceLogs => _practiceLogs;
  Map<int, String> get topicNames => _topicNames;

  List<KetQuaLuyenTap> get filteredPracticeLogs {
    switch (_practiceFilter) {
      case PracticeHistoryFilter.all:
        return _practiceLogs;
      case PracticeHistoryFilter.quiz:
        return _practiceLogs.where((e) => !e.isCameraPractice).toList();
      case PracticeHistoryFilter.camera:
        return _practiceLogs.where((e) => e.isCameraPractice).toList();
    }
  }

  int get quizPracticeCount =>
      _practiceLogs.where((e) => !e.isCameraPractice).length;

  int get cameraPracticeCount =>
      _practiceLogs.where((e) => e.isCameraPractice).length;

  void setPracticeFilter(PracticeHistoryFilter filter) {
    if (_practiceFilter == filter) return;
    _practiceFilter = filter;
    notifyListeners();
  }

  /// Tổng số phiên luyện tập đã hoàn thành.
  int get totalPracticeSessions => _practiceLogs.length;

  /// Độ chính xác trung bình (0–100%) trên toàn bộ câu hỏi đã luyện.
  int get averageAccuracyPercent {
    var totalQ = 0;
    var totalCorrect = 0;
    for (final log in _practiceLogs) {
      totalQ += log.tongSoCau;
      totalCorrect += log.soCauDung;
    }
    if (totalQ == 0) return 0;
    return ((totalCorrect / totalQ) * 100).round();
  }

  /// Tỷ lệ chính xác (0.0–1.0) theo từng chủ đề (`MaChuDe`).
  Map<int, double> get accuracyByTopic {
    final totalMap = <int, int>{};
    final correctMap = <int, int>{};
    for (final log in _practiceLogs) {
      totalMap[log.maChuDe] = (totalMap[log.maChuDe] ?? 0) + log.tongSoCau;
      correctMap[log.maChuDe] = (correctMap[log.maChuDe] ?? 0) + log.soCauDung;
    }
    return {
      for (final entry in totalMap.entries)
        if (entry.value > 0)
          entry.key: (correctMap[entry.key] ?? 0) / entry.value,
    };
  }

  /// Chuỗi ngày hoạt động liên tiếp (Streak) tính từ hôm nay hoặc hôm qua.
  int get currentStreakDays => computeStreakDays([
        for (final p in _practiceLogs) p.thoiGianHoanThanh,
        for (final c in _commLogs) c.thoiGianPhat,
      ]);

  /// Tính chuỗi ngày liên tiếp từ danh sách mốc thời gian (thuần logic, dễ test).
  static int computeStreakDays(List<DateTime> timestamps, {DateTime? now}) {
    if (timestamps.isEmpty) return 0;
    final ref = now ?? DateTime.now();
    DateTime dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

    final activeDays = timestamps.map(dayOnly).toSet();
    final today = dayOnly(ref);
    var cursor = activeDays.contains(today)
        ? today
        : today.subtract(const Duration(days: 1));

    var streak = 0;
    while (activeDays.contains(cursor)) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  Future<void> setSosOnly(bool value) async {
    if (_sosOnly == value) return;
    _sosOnly = value;
    notifyListeners();
    await loadHistory();
  }

  Future<void> loadHistory() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final userId = Session.instance.currentUserId;
    final topicMap = <int, String>{..._topicNames};

    try {
      final db = await DatabaseHelper.instance.database;

      final topicRows = await db.query(TenBang.chuDe);
      for (final row in topicRows) {
        final topic = ChuDe.fromMap(row);
        if (topic.maChuDe != null) {
          topicMap[topic.maChuDe!] = topic.tenChuDe;
        }
      }

      final commRows = await db.query(
        TenBang.lichSuGiaoTiep,
        where: _sosOnly
            ? 'MaNguoiDung = ? AND DaKichHoatSOS = 1'
            : 'MaNguoiDung = ?',
        whereArgs: [userId],
        orderBy: 'ThoiGianPhat DESC',
      );
      _commLogs = commRows.map(LichSuGiaoTiep.fromMap).toList();

      final practiceRows = await db.query(
        TenBang.ketQuaLuyenTap,
        where: 'MaNguoiDung = ?',
        whereArgs: [userId],
        orderBy: 'ThoiGianHoanThanh DESC',
      );
      _practiceLogs = practiceRows.map(KetQuaLuyenTap.fromMap).toList();
      _topicNames = topicMap;
    } catch (e) {
      debugPrint('Đọc lịch sử thất bại: $e');
      _commLogs = const [];
      _practiceLogs = const [];
      _errorMessage = 'Không thể tải dữ liệu lịch sử từ SQLite.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
