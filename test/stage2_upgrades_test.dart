import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handspeak_mobile_app/core/models/models.dart';
import 'package:handspeak_mobile_app/core/providers/app_settings_provider.dart';
import 'package:handspeak_mobile_app/core/providers/history_provider.dart';
import 'package:handspeak_mobile_app/features/hand_tracking/data/default_gesture_templates.dart';
import 'package:handspeak_mobile_app/features/hand_tracking/services/template_scorer.dart';
import 'package:handspeak_mobile_app/features/tts_emergency/communication_screen.dart';
import 'package:handspeak_mobile_app/features/tts_emergency/emergency_service.dart';
import 'package:handspeak_mobile_app/features/tts_emergency/gesture_communication_service.dart';
import 'package:handspeak_mobile_app/features/tts_emergency/tts_service.dart';
import 'package:provider/provider.dart';

class _SilentTts extends TtsService {
  _SilentTts() : super.protected();
  final List<String> spoken = [];

  @override
  Future<void> speak(
    String text, {
    double speechRate = 0.5,
    String languageCode = 'vi-VN',
  }) async {
    spoken.add(text);
  }

  @override
  Future<void> stop() async {}
}

class _SilentEmergency extends EmergencyService {
  _SilentEmergency() : super.protected();
  @override
  Future<void> trigger() async {}
  @override
  Future<void> stop() async {}
}

void main() {
  group('Giai đoạn 2 — AI 12 khuôn & Streak', () {
    test('Đủ 12 khuôn AI mở rộng và tự chấm điểm đạt >= 90%', () {
      expect(DefaultGestureTemplates.all.length, equals(12));
      expect(MaNhanDienAI.allWithExtended.length, equals(12));

      const scorer = TemplateScorer();
      for (final template in [
        DefaultGestureTemplates.iLoveYou,
        DefaultGestureTemplates.callMe,
        DefaultGestureTemplates.pinkyOnly,
      ]) {
        final score = scorer.score(template.referenceLandmarks, template);
        expect(score.percentage, greaterThanOrEqualTo(90));
        expect(score.isPassing, isTrue);
      }
    });

    test('HistoryProvider.computeStreakDays tính đúng chuỗi ngày liên tiếp', () {
      final now = DateTime(2026, 12, 23, 18, 0);
      expect(HistoryProvider.computeStreakDays([], now: now), 0);

      final streak3 = HistoryProvider.computeStreakDays([
        DateTime(2026, 12, 23, 9, 0),
        DateTime(2026, 12, 22, 14, 0),
        DateTime(2026, 12, 21, 20, 0),
        DateTime(2026, 12, 18, 10, 0), // ngắt quãng
      ], now: now);
      expect(streak3, 3);
    });

    test('KetQuaLuyenTap phân biệt đúng Lịch sử Trắc nghiệm và Lịch sử Camera', () {
      final now = DateTime(2026, 12, 23, 22, 0);
      final quizLog = KetQuaLuyenTap(
        maNguoiDung: 1,
        maChuDe: 1,
        tongSoCau: 10,
        soCauDung: 8,
        thoiGianHoanThanh: now,
        loaiLuyenTap: LoaiCauHoi.imageQuiz,
      );
      final camLog = KetQuaLuyenTap(
        maNguoiDung: 1,
        maChuDe: 1,
        tongSoCau: 5,
        soCauDung: 5,
        thoiGianHoanThanh: now,
        loaiLuyenTap: LoaiCauHoi.cameraPractice,
      );

      final quizRestored = KetQuaLuyenTap.fromMap(quizLog.toMap());
      final camRestored = KetQuaLuyenTap.fromMap(camLog.toMap());
      expect(quizRestored.isCameraPractice, isFalse);
      expect(camRestored.isCameraPractice, isTrue);
    });
  });

  group('Giai đoạn 2 — Giao tiếp 2 chiều, Câu nhanh & Ghép câu', () {
    testWidgets('Mở Câu nhanh và phát âm, mở Nghe 2 chiều nhập chữ lớn', (tester) async {
      final tts = _SilentTts();
      final saved = <LichSuGiaoTiep>[];
      final service = GestureCommunicationService(
        tts: tts,
        emergency: _SilentEmergency(),
        saveHistory: (r) async => saved.add(r),
      );

      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => AppSettingsProvider(),
          child: MaterialApp(
            home: CommunicationScreen(service: service),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      // 1. Mở Câu thoại nhanh và chọn câu
      await tester.ensureVisible(find.text('Câu nhanh'));
      await tester.tap(find.text('Câu nhanh'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Câu thoại nhanh 1 chạm'), findsOneWidget);

      await tester.tap(find.text('Cảm ơn bạn rất nhiều!'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(tts.spoken, contains('Cảm ơn bạn rất nhiều!'));
      expect(saved.last.noiDungDaPhat, 'Cảm ơn bạn rất nhiều!');

      // 2. Mở Nghe 2 chiều và gõ tin nhắn từ người đối diện
      await tester.ensureVisible(find.text('Nghe 2 chiều'));
      await tester.tap(find.text('Nghe 2 chiều'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Nghe người đối diện (Giao tiếp 2 chiều)'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Bạn muốn uống nước ấm không?');
      await tester.tap(find.byIcon(Icons.send));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Bạn muốn uống nước ấm không?'), findsOneWidget);
      await tester.tap(find.text('Lưu vào lịch sử & Đóng'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(saved.last.noiDungDaPhat, '[Nghe] Bạn muốn uống nước ấm không?');
    });
  });
}
