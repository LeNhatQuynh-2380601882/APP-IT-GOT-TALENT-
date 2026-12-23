# HandSpeak

Ứng dụng Flutter hỗ trợ giao tiếp bằng ngôn ngữ ký hiệu và cẩm nang ngôn ngữ cơ thể.

## Các tính năng chính

1. **Giao tiếp bằng camera (Hand Tracking + TTS + SOS):**
   - Nhận diện cử chỉ bàn tay (21 khớp) theo thời gian thực qua camera.
   - Đọc thành giọng nói tiếng Việt (Text-to-Speech) kèm hiển thị chữ lớn, tương phản cao.
   - Hỗ trợ cảnh báo khẩn cấp SOS (phát còi báo động + rung máy) khi thực hiện cử chỉ nắm tay.
   - Lưu lịch sử giao tiếp và có cooldown tránh đọc lặp liên tục.
2. **Từ điển ký hiệu & Ngôn ngữ cơ thể:**
   - Tra cứu ký hiệu theo chủ đề, tìm kiếm nhanh, xem hướng dẫn từng bước và nghe phát âm mẫu.
3. **Luyện tập & Lịch sử:**
   - Trắc nghiệm hình ảnh và thực hành cử chỉ trực tiếp trước camera có chấm điểm theo khuôn mẫu.
   - Theo dõi lịch sử giao tiếp và kết quả luyện tập.
4. **Tài khoản & Tùy chỉnh cử chỉ:**
   - Quản lý người dùng, tùy chỉnh câu thoại riêng cho từng cử chỉ, cấu hình tốc độ đọc và bật/tắt cảnh báo SOS.

## Cấu trúc thư mục

```text
lib/
├── main.dart                       # Điểm vào ứng dụng và điều hướng chính
├── core/
│   ├── database/                   # DatabaseHelper (SQLite) và dữ liệu mẫu (seed_data)
│   ├── l10n/                       # Chuỗi ngôn ngữ / bản địa hóa
│   ├── models/                     # Các Model theo lược đồ CSDL
│   ├── providers/                  # State management (Provider)
│   ├── session/                    # Quản lý phiên người dùng hiện tại
│   ├── theme/                      # Giao diện dễ tiếp cận (chữ to, tương phản cao)
│   └── widgets/                    # Các widget dùng chung
└── features/
    ├── tts_emergency/              # Đọc giọng nói (TTS), cảnh báo SOS, màn hình Giao tiếp
    ├── hand_tracking/              # Camera, nhận diện 21 khớp bàn tay và chấm điểm cử chỉ
    ├── auth_custom_gesture/        # Đăng nhập và tùy chỉnh cử chỉ
    ├── dictionary/                 # Từ điển ký hiệu và chi tiết ký hiệu
    └── quiz_history/               # Luyện tập (Quiz / Camera) và lịch sử giao tiếp
```

## Cơ sở dữ liệu (SQLite)

Gồm 8 bảng: `NGUOI_DUNG`, `CHU_DE`, `KY_HIEU`, `BUOC_THUC_HIEN`, `CAU_HINH_CU_CHI`, `LICH_SU_GIAO_TIEP`, `CAU_HOI_QUIZ`, `KET_QUA_LUYEN_TAP`.

## Hướng dẫn cài đặt và chạy dự án

1. Cài đặt dependencies:
   ```bash
   flutter pub get
   ```
2. Kiểm tra mã nguồn và unit test:
   ```bash
   flutter analyze
   flutter test
   ```
3. Cắm thiết bị Android (hoặc mở Android Emulator) và chạy ứng dụng:
   ```bash
   flutter run
   ```

> **Lưu ý:** Ứng dụng sử dụng SQLite và nhận diện bàn tay trên Android (`minSdk >= 24`), nên cần chạy trên thiết bị/máy ảo Android.
