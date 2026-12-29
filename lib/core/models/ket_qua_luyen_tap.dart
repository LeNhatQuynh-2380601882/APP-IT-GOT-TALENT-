import 'enums.dart';

class KetQuaLuyenTap {
  const KetQuaLuyenTap({
    this.maKetQua,
    required this.maNguoiDung,
    required this.maChuDe,
    required this.tongSoCau,
    required this.soCauDung,
    required this.thoiGianHoanThanh,
    this.loaiLuyenTap = LoaiCauHoi.imageQuiz,
  });

  final int? maKetQua;
  final int maNguoiDung;
  final int maChuDe;
  final int tongSoCau;
  final int soCauDung;
  final DateTime thoiGianHoanThanh;

  /// Phân loại phiên luyện tập: `IMAGE_QUIZ` (trắc nghiệm) hoặc `CAMERA_PRACTICE` (camera cơ bản & mở rộng).
  final String loaiLuyenTap;

  bool get isCameraPractice => loaiLuyenTap == LoaiCauHoi.cameraPractice;

  factory KetQuaLuyenTap.fromMap(Map<String, Object?> map) {
    return KetQuaLuyenTap(
      maKetQua: map['MaKetQua'] as int?,
      maNguoiDung: map['MaNguoiDung'] as int,
      maChuDe: map['MaChuDe'] as int,
      tongSoCau: map['TongSoCau'] as int,
      soCauDung: map['SoCauDung'] as int,
      thoiGianHoanThanh: DateTime.parse(map['ThoiGianHoanThanh'] as String),
      loaiLuyenTap: (map['LoaiLuyenTap'] as String?) ?? LoaiCauHoi.imageQuiz,
    );
  }

  Map<String, Object?> toMap() {
    return {
      if (maKetQua != null) 'MaKetQua': maKetQua,
      'MaNguoiDung': maNguoiDung,
      'MaChuDe': maChuDe,
      'TongSoCau': tongSoCau,
      'SoCauDung': soCauDung,
      'ThoiGianHoanThanh': thoiGianHoanThanh.toIso8601String(),
      'LoaiLuyenTap': loaiLuyenTap,
    };
  }
}
