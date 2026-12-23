import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handspeak_mobile_app/core/models/models.dart';
import 'package:handspeak_mobile_app/core/providers/app_settings_provider.dart';
import 'package:handspeak_mobile_app/core/session/session.dart';
import 'package:handspeak_mobile_app/features/auth_custom_gesture/auth_custom_gesture_screen.dart';
import 'package:handspeak_mobile_app/features/auth_custom_gesture/auth_gesture_service.dart';
import 'package:provider/provider.dart';

void main() {
  setUp(() {
    Session.instance.currentUser = null;
  });

  group('AuthGestureService helpers', () {
    test('hashPassword ổn định, không phân biệt hoa thường email và khác nhau theo mật khẩu', () {
      final h1 = AuthGestureService.hashPassword('secret123', email: 'User@Test.com');
      final h2 = AuthGestureService.hashPassword('secret123', email: 'user@test.com');
      final h3 = AuthGestureService.hashPassword('other123', email: 'user@test.com');

      expect(h1, equals(h2));
      expect(h1.length, equals(64));
      expect(h1, isNot(equals(h3)));
      expect(h1, isNot(contains('secret123')));
    });

    test('GestureConfigItem ưu tiên câu thoại tùy chỉnh và trạng thái SOS từ CauHinhCuChi', () {
      const sign = KyHieu(
        maKyHieu: 1,
        maChuDe: 1,
        maNhanDienAI: MaNhanDienAI.oneFinger,
        tenKyHieu: 'Một ngón tay',
        yNghiaMacDinh: 'Tôi cần uống nước',
      );
      const defaultItem = GestureConfigItem(kyHieu: sign);
      expect(defaultItem.effectivePhrase, 'Tôi cần uống nước');
      expect(defaultItem.isSosEnabled, isFalse);
      expect(defaultItem.isEnabled, isTrue);

      const customItem = GestureConfigItem(
        kyHieu: sign,
        cauHinh: CauHinhCuChi(
          maNguoiDung: 1,
          maKyHieu: 1,
          cauThoaiTuyChinh: 'Cho tôi một ly nước ấm',
          batCanhBaoSOS: true,
          trangThaiSuDung: false,
        ),
      );
      expect(customItem.effectivePhrase, 'Cho tôi một ly nước ấm');
      expect(customItem.isSosEnabled, isTrue);
      expect(customItem.isEnabled, isFalse);
    });

    test('updateSpeechRate cập nhật Session ngay cả khi SQLite chưa khả dụng trong test', () async {
      await AuthGestureService.instance.updateSpeechRate(0.8);
      expect(Session.instance.currentUser?.tocDoDocTTS, closeTo(0.8, 0.001));
    });

    test('AppSettingsProvider lưu và khôi phục ThemeMode và AppLanguage', () async {
      final store = <String, String>{};
      final p1 = AppSettingsProvider(
        reader: (k) async => store[k],
        writer: (k, v) async => store[k] = v,
      );
      p1.setThemeMode(ThemeMode.dark);
      p1.setLanguage(AppLanguage.en);

      final p2 = AppSettingsProvider(
        reader: (k) async => store[k],
        writer: (k, v) async => store[k] = v,
      );
      await p2.loadFromStorage();
      expect(p2.isDarkMode, isTrue);
      expect(p2.isEnglish, isTrue);
    });
  });

  group('AuthCustomGestureScreen UI', () {
    testWidgets('hiển thị nút Đăng nhập, Đăng ký và mở hộp thoại tùy chỉnh cử chỉ', (tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => AppSettingsProvider(),
          child: const MaterialApp(
            home: AuthCustomGestureScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Đăng nhập'), findsOneWidget);
      expect(find.text('Đăng ký'), findsOneWidget);

      // Cuộn xuống danh sách tùy chỉnh cử chỉ và nhấn vào cử chỉ đầu tiên
      await tester.scrollUntilVisible(
        find.text('Một ngón tay'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Một ngón tay'));
      await tester.pumpAndSettle();

      expect(find.text('Câu thoại tùy chỉnh'), findsOneWidget);
      expect(find.text('Bật cảnh báo SOS'), findsOneWidget);
      expect(find.text('Kích hoạt cử chỉ'), findsOneWidget);
    });
  });
}
