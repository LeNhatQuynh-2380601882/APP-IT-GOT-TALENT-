abstract final class VaiTro {
  static const String user = 'USER';
  static const String caregiver = 'CAREGIVER';
  static const String admin = 'ADMIN';
}

abstract final class LoaiCauHoi {
  static const String imageQuiz = 'IMAGE_QUIZ';
  static const String cameraPractice = 'CAMERA_PRACTICE';
}

abstract final class MaNhanDienAI {
  static const String oneFinger = 'ONE_FINGER';
  static const String twoFingers = 'TWO_FINGERS';
  static const String threeFingers = 'THREE_FINGERS';
  static const String openPalm = 'OPEN_PALM';
  static const String fist = 'FIST';

  // Các cử chỉ mở rộng lấy cảm hứng từ bộ KVSL & ngôn ngữ ký hiệu quốc tế
  static const String fourFingers = 'FOUR_FINGERS';
  static const String thumbUp = 'THUMB_UP';
  static const String okSign = 'OK_SIGN';
  static const String letterL = 'LETTER_L';
  static const String iLoveYou = 'I_LOVE_YOU';
  static const String callMe = 'CALL_ME';
  static const String pinkyOnly = 'PINKY_ONLY';

  static const List<String> all = [
    oneFinger,
    twoFingers,
    threeFingers,
    openPalm,
    fist,
  ];

  static const List<String> extended = [
    fourFingers,
    thumbUp,
    okSign,
    letterL,
    iLoveYou,
    callMe,
    pinkyOnly,
  ];

  static const List<String> allWithExtended = [
    ...all,
    ...extended,
  ];
}
