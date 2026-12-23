import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/database/database_helper.dart';
import '../../core/database/seed_data.dart';
import '../../core/models/models.dart';
import '../../core/session/session.dart';

/// Kết hợp một ký hiệu AI với cấu hình tùy chỉnh hiện tại của người dùng.
class GestureConfigItem {
  const GestureConfigItem({
    required this.kyHieu,
    this.cauHinh,
  });

  final KyHieu kyHieu;
  final CauHinhCuChi? cauHinh;

  String get effectivePhrase {
    final custom = cauHinh?.cauThoaiTuyChinh?.trim();
    if (custom != null && custom.isNotEmpty) return custom;
    return kyHieu.yNghiaMacDinh;
  }

  bool get isSosEnabled =>
      cauHinh?.batCanhBaoSOS ??
      (kyHieu.mucDoKhanCap || kyHieu.maNhanDienAI == MaNhanDienAI.fist);

  bool get isEnabled => cauHinh?.trangThaiSuDung ?? true;
}

/// Dịch vụ quản lý tài khoản (Đăng nhập / Đăng ký / Đăng xuất),
/// lưu tốc độ đọc TTS và CRUD bảng `CAU_HINH_CU_CHI`.
class AuthGestureService {
  AuthGestureService({Future<Database> Function()? dbProvider})
      : _dbProvider = dbProvider ?? (() => DatabaseHelper.instance.database);

  static final AuthGestureService instance = AuthGestureService();

  final Future<Database> Function() _dbProvider;

  /// Băm mật khẩu bằng SHA-256 thuần Dart (kèm salt ứng dụng) để không lưu plaintext.
  static String hashPassword(String password, {required String email}) {
    final normalized = '${email.trim().toLowerCase()}|handspeak_v1|$password';
    return _sha256Hex(utf8.encode(normalized));
  }

  static const String _keyLastUserId = 'last_user_id';

  /// Nạp người dùng hiện tại vào [Session] khi khởi động ứng dụng.
  Future<NguoiDung> loadCurrentUser() async {
    var targetId = Session.instance.currentUserId;
    try {
      final db = await _dbProvider();
      if (Session.instance.currentUser == null) {
        final savedId = await DatabaseHelper.instance.getSetting(_keyLastUserId);
        final parsed = savedId != null ? int.tryParse(savedId) : null;
        if (parsed != null && parsed > 0) {
          targetId = parsed;
        }
      }
      final rows = await db.query(
        TenBang.nguoiDung,
        where: 'MaNguoiDung = ?',
        whereArgs: [targetId],
        limit: 1,
      );
      if (rows.isNotEmpty) {
        final user = NguoiDung.fromMap(rows.first);
        Session.instance.currentUser = user;
        return user;
      }
    } catch (e) {
      debugPrint('Nạp người dùng hiện tại thất bại: $e');
    }

    final fallback = Session.instance.currentUser ?? SeedData.nguoiDung.first;
    Session.instance.currentUser = fallback;
    return fallback;
  }

  /// Đăng ký tài khoản mới và tự động đăng nhập.
  Future<NguoiDung> register({
    required String hoTen,
    required String email,
    required String password,
  }) async {
    final cleanName = hoTen.trim();
    final cleanEmail = email.trim().toLowerCase();
    if (cleanName.isEmpty) {
      throw const FormatException('Vui lòng nhập họ tên.');
    }
    if (!cleanEmail.contains('@') || !cleanEmail.contains('.')) {
      throw const FormatException('Email không hợp lệ.');
    }
    if (password.length < 6) {
      throw const FormatException('Mật khẩu phải có ít nhất 6 ký tự.');
    }

    final db = await _dbProvider();
    final existing = await db.query(
      TenBang.nguoiDung,
      where: 'LOWER(Email) = ?',
      whereArgs: [cleanEmail],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      throw const FormatException('Email này đã được đăng ký.');
    }

    final newUser = NguoiDung(
      hoTen: cleanName,
      email: cleanEmail,
      matKhauHash: hashPassword(password, email: cleanEmail),
      tocDoDocTTS: Session.instance.currentUser?.tocDoDocTTS ?? 0.5,
      ngayTao: DateTime.now(),
    );
    final id = await db.insert(TenBang.nguoiDung, newUser.toMap());
    final saved = newUser.copyWith(maNguoiDung: id);
    Session.instance.currentUser = saved;
    await _saveLastUserId(id);
    return saved;
  }

  /// Đăng nhập bằng email và mật khẩu.
  Future<NguoiDung> login({
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty || password.isEmpty) {
      throw const FormatException('Vui lòng nhập đầy đủ email và mật khẩu.');
    }

    final db = await _dbProvider();
    final rows = await db.query(
      TenBang.nguoiDung,
      where: 'LOWER(Email) = ?',
      whereArgs: [cleanEmail],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw const FormatException('Email hoặc mật khẩu không đúng.');
    }

    final user = NguoiDung.fromMap(rows.first);
    final expectedHash = hashPassword(password, email: cleanEmail);
    if (user.matKhauHash != expectedHash) {
      throw const FormatException('Email hoặc mật khẩu không đúng.');
    }

    Session.instance.currentUser = user;
    if (user.maNguoiDung != null) {
      await _saveLastUserId(user.maNguoiDung!);
    }
    return user;
  }

  /// Đăng xuất về tài khoản Khách mặc định (`MaNguoiDung = 1`).
  Future<NguoiDung> logoutToGuest() async {
    Session.instance.currentUser = null;
    await _saveLastUserId(Session.guestUserId);
    try {
      final db = await _dbProvider();
      final rows = await db.query(
        TenBang.nguoiDung,
        where: 'MaNguoiDung = ?',
        whereArgs: [Session.guestUserId],
        limit: 1,
      );
      if (rows.isNotEmpty) {
        final guest = NguoiDung.fromMap(rows.first);
        Session.instance.currentUser = guest;
        return guest;
      }
    } catch (e) {
      debugPrint('Chuyển về tài khoản Khách thất bại: $e');
    }
    final guest = SeedData.nguoiDung.first;
    Session.instance.currentUser = guest;
    return guest;
  }

  /// Lưu tốc độ đọc TTS vào [Session] và SQLite `NGUOI_DUNG`.
  Future<void> updateSpeechRate(double rate) async {
    final clamped = rate.clamp(0.2, 1.0);
    final current = Session.instance.currentUser ?? SeedData.nguoiDung.first;
    final updated = current.copyWith(tocDoDocTTS: clamped);
    Session.instance.currentUser = updated;

    try {
      final db = await _dbProvider();
      await db.update(
        TenBang.nguoiDung,
        {'TocDoDocTTS': clamped},
        where: 'MaNguoiDung = ?',
        whereArgs: [Session.instance.currentUserId],
      );
    } catch (e) {
      debugPrint('Lưu tốc độ đọc TTS vào SQLite thất bại: $e');
    }
  }

  /// Đọc danh sách các ký hiệu có mã nhận diện AI kèm cấu hình riêng của người dùng.
  Future<List<GestureConfigItem>> loadGestureConfigs() async {
    final userId = Session.instance.currentUserId;
    List<KyHieu> aiSigns = const [];
    final configBySignId = <int, CauHinhCuChi>{};

    try {
      final db = await _dbProvider();
      final signRows = await db.query(
        TenBang.kyHieu,
        where: 'MaNhanDienAI IS NOT NULL',
        orderBy: 'MaKyHieu ASC',
      );
      aiSigns = signRows.map(KyHieu.fromMap).toList();

      final cfgRows = await db.query(
        TenBang.cauHinhCuChi,
        where: 'MaNguoiDung = ?',
        whereArgs: [userId],
      );
      for (final row in cfgRows) {
        final cfg = CauHinhCuChi.fromMap(row);
        configBySignId[cfg.maKyHieu] = cfg;
      }
    } catch (e) {
      debugPrint('Đọc CAU_HINH_CU_CHI thất bại, dùng SeedData: $e');
    }

    if (aiSigns.isEmpty) {
      aiSigns = SeedData.kyHieu
          .where((k) => k.maNhanDienAI != null)
          .toList(growable: false);
    }

    return [
      for (final sign in aiSigns)
        GestureConfigItem(
          kyHieu: sign,
          cauHinh: sign.maKyHieu != null ? configBySignId[sign.maKyHieu!] : null,
        ),
    ];
  }

  /// Lưu hoặc cập nhật cấu hình cử chỉ cho người dùng hiện tại.
  Future<void> saveGestureConfig({
    required int maKyHieu,
    String? cauThoaiTuyChinh,
    required bool batCanhBaoSOS,
    required bool trangThaiSuDung,
  }) async {
    final userId = Session.instance.currentUserId;
    final trimmed = cauThoaiTuyChinh?.trim();
    final record = CauHinhCuChi(
      maNguoiDung: userId,
      maKyHieu: maKyHieu,
      cauThoaiTuyChinh: (trimmed != null && trimmed.isNotEmpty) ? trimmed : null,
      batCanhBaoSOS: batCanhBaoSOS,
      trangThaiSuDung: trangThaiSuDung,
    );

    final db = await _dbProvider();
    await db.insert(
      TenBang.cauHinhCuChi,
      record.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Khôi phục cấu hình cử chỉ về mặc định bằng cách xóa dòng tùy chỉnh.
  Future<void> resetGestureConfig(int maKyHieu) async {
    final userId = Session.instance.currentUserId;
    final db = await _dbProvider();
    await db.delete(
      TenBang.cauHinhCuChi,
      where: 'MaNguoiDung = ? AND MaKyHieu = ?',
      whereArgs: [userId, maKyHieu],
    );
  }

  Future<void> _saveLastUserId(int userId) async {
    try {
      await DatabaseHelper.instance.setSetting(_keyLastUserId, '$userId');
    } catch (e) {
      debugPrint('Lưu phiên người dùng thất bại: $e');
    }
  }
}

/// SHA-256 thuần Dart theo FIPS 180-4 (không cần thêm dependency ngoài).
String _sha256Hex(List<int> input) {
  const k = <int>[
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
    0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
    0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
    0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
    0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
    0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
    0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
    0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
    0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  ];
  final h = <int>[
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
    0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
  ];

  final bitLen = input.length * 8;
  final padded = <int>[...input, 0x80];
  while ((padded.length % 64) != 56) {
    padded.add(0);
  }
  for (var shift = 56; shift >= 0; shift -= 8) {
    padded.add((bitLen >> shift) & 0xff);
  }

  int rotr(int x, int n) => ((x & 0xffffffff) >> n) | ((x << (32 - n)) & 0xffffffff);

  final w = List<int>.filled(64, 0);
  for (var i = 0; i < padded.length; i += 64) {
    for (var j = 0; j < 16; j++) {
      final idx = i + j * 4;
      w[j] = ((padded[idx] << 24) |
              (padded[idx + 1] << 16) |
              (padded[idx + 2] << 8) |
              padded[idx + 3]) &
          0xffffffff;
    }
    for (var j = 16; j < 64; j++) {
      final s0 = rotr(w[j - 15], 7) ^ rotr(w[j - 15], 18) ^ ((w[j - 15] & 0xffffffff) >> 3);
      final s1 = rotr(w[j - 2], 17) ^ rotr(w[j - 2], 19) ^ ((w[j - 2] & 0xffffffff) >> 10);
      w[j] = (w[j - 16] + s0 + w[j - 7] + s1) & 0xffffffff;
    }

    var a = h[0], b = h[1], c = h[2], d = h[3];
    var e = h[4], f = h[5], g = h[6], hh = h[7];

    for (var j = 0; j < 64; j++) {
      final s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      final ch = (e & f) ^ ((~e & 0xffffffff) & g);
      final temp1 = (hh + s1 + ch + k[j] + w[j]) & 0xffffffff;
      final s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final temp2 = (s0 + maj) & 0xffffffff;

      hh = g;
      g = f;
      f = e;
      e = (d + temp1) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) & 0xffffffff;
    }

    h[0] = (h[0] + a) & 0xffffffff;
    h[1] = (h[1] + b) & 0xffffffff;
    h[2] = (h[2] + c) & 0xffffffff;
    h[3] = (h[3] + d) & 0xffffffff;
    h[4] = (h[4] + e) & 0xffffffff;
    h[5] = (h[5] + f) & 0xffffffff;
    h[6] = (h[6] + g) & 0xffffffff;
    h[7] = (h[7] + hh) & 0xffffffff;
  }

  final buf = StringBuffer();
  for (final word in h) {
    buf.write(word.toRadixString(16).padLeft(8, '0'));
  }
  return buf.toString();
}
