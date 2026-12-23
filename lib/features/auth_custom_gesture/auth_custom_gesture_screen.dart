import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/providers/app_settings_provider.dart';
import '../../core/providers/history_provider.dart';
import '../../core/session/session.dart';
import '../../core/widgets/responsive_layout.dart';
import '../tts_emergency/tts_service.dart';
import 'auth_gesture_service.dart';

/// Màn hình Tài khoản, Cài đặt & Tùy chỉnh cử chỉ:
/// - Đăng nhập, Đăng ký, Đăng xuất về chế độ Khách (SQLite `NGUOI_DUNG`).
/// - Chuyển đổi Dark Mode và Đa ngôn ngữ Việt / Anh qua Provider.
/// - Điều chỉnh và lưu tốc độ đọc TTS (`TocDoDocTTS`) + nghe thử.
/// - Tùy chỉnh câu thoại riêng, bật/tắt cảnh báo SOS và trạng thái dùng cho từng cử chỉ (`CAU_HINH_CU_CHI`).
class AuthCustomGestureScreen extends StatefulWidget {
  const AuthCustomGestureScreen({super.key, this.authService});

  final AuthGestureService? authService;

  @override
  State<AuthCustomGestureScreen> createState() =>
      _AuthCustomGestureScreenState();
}

class _AuthCustomGestureScreenState extends State<AuthCustomGestureScreen> {
  late final AuthGestureService _service =
      widget.authService ?? AuthGestureService.instance;

  double _speechRate = Session.instance.currentUser?.tocDoDocTTS ?? 0.5;
  bool _testingVoice = false;
  bool _loadingConfigs = true;
  List<GestureConfigItem> _gestureConfigs = const [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loadingConfigs = true);
    final user = await _service.loadCurrentUser();
    final configs = await _service.loadGestureConfigs();
    if (!mounted) return;
    setState(() {
      _speechRate = user.tocDoDocTTS.clamp(0.2, 1.0);
      _gestureConfigs = configs;
      _loadingConfigs = false;
    });
  }

  String _currentLanguageCode() {
    try {
      final isEn = context.read<AppSettingsProvider>().isEnglish;
      return isEn ? 'en-US' : 'vi-VN';
    } catch (_) {
      return 'vi-VN';
    }
  }

  void _refreshHistoryIfAvailable() {
    try {
      context.read<HistoryProvider>().loadHistory();
    } catch (_) {}
  }

  bool get _isGuest =>
      Session.instance.currentUserId == Session.guestUserId &&
      (Session.instance.currentUser?.email == 'guest@handspeak.local' ||
          Session.instance.currentUser == null);

  Future<void> _testVoice(AppStrings strings) async {
    setState(() => _testingVoice = true);
    try {
      await TtsService.instance.speak(
        strings.t(
          'Xin chào, đây là giọng đọc thử của ứng dụng HandSpeak.',
          'Hello, this is a voice preview from HandSpeak.',
        ),
        speechRate: _speechRate,
        languageCode: _currentLanguageCode(),
      );
    } catch (e) {
      debugPrint('Thử giọng đọc thất bại: $e');
    } finally {
      if (mounted) setState(() => _testingVoice = false);
    }
  }

  Future<void> _openAuthDialog(AppStrings strings, {required bool isRegister}) async {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    String? errorText;
    bool submitting = false;

    final success = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: Text(
                isRegister
                    ? strings.t('Đăng ký tài khoản', 'Create Account')
                    : strings.t('Đăng nhập', 'Sign In'),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isRegister) ...[
                      TextField(
                        controller: nameCtrl,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: strings.t('Họ và tên', 'Full Name'),
                          prefixIcon: const Icon(Icons.badge_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: passCtrl,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: strings.t('Mật khẩu', 'Password'),
                        prefixIcon: const Icon(Icons.lock_outline),
                      ),
                    ),
                    if (errorText != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        errorText!,
                        style: TextStyle(
                          color: Theme.of(ctx).colorScheme.error,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: submitting ? null : () => Navigator.pop(dialogCtx, false),
                  child: Text(strings.t('Hủy', 'Cancel')),
                ),
                FilledButton(
                  onPressed: submitting
                      ? null
                      : () async {
                          setDialogState(() {
                            submitting = true;
                            errorText = null;
                          });
                          try {
                            if (isRegister) {
                              await _service.register(
                                hoTen: nameCtrl.text,
                                email: emailCtrl.text,
                                password: passCtrl.text,
                              );
                            } else {
                              await _service.login(
                                email: emailCtrl.text,
                                password: passCtrl.text,
                              );
                            }
                            if (dialogCtx.mounted) {
                              Navigator.pop(dialogCtx, true);
                            }
                          } on FormatException catch (e) {
                            setDialogState(() {
                              errorText = e.message;
                              submitting = false;
                            });
                          } catch (e) {
                            setDialogState(() {
                              errorText = strings.t(
                                'Không thể xử lý tài khoản trên môi trường này.',
                                'Unable to complete account action here.',
                              );
                              submitting = false;
                            });
                          }
                        },
                  child: Text(
                    isRegister
                        ? strings.t('Đăng ký', 'Register')
                        : strings.t('Đăng nhập', 'Sign In'),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    nameCtrl.dispose();
    emailCtrl.dispose();
    passCtrl.dispose();

    if (success == true && mounted) {
      await _loadData();
      _refreshHistoryIfAvailable();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isRegister
                ? strings.t('Đăng ký thành công!', 'Account created!')
                : strings.t('Đăng nhập thành công!', 'Signed in!'),
          ),
        ),
      );
    }
  }

  Future<void> _logout(AppStrings strings) async {
    await _service.logoutToGuest();
    if (!mounted) return;
    await _loadData();
    _refreshHistoryIfAvailable();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          strings.t('Đã chuyển về chế độ Khách.', 'Switched to Guest mode.'),
        ),
      ),
    );
  }

  Future<void> _openEditGestureDialog(
    AppStrings strings,
    GestureConfigItem item,
  ) async {
    final signId = item.kyHieu.maKyHieu;
    if (signId == null) return;

    final phraseCtrl = TextEditingController(
      text: item.cauHinh?.cauThoaiTuyChinh ?? '',
    );
    var sosEnabled = item.isSosEnabled;
    var enabled = item.isEnabled;

    final result = await showDialog<String>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: Text(item.kyHieu.tenKyHieu),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${strings.t('Mặc định', 'Default')}: ${item.kyHieu.yNghiaMacDinh}',
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: phraseCtrl,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: strings.t(
                          'Câu thoại tùy chỉnh',
                          'Custom Spoken Phrase',
                        ),
                        hintText: item.kyHieu.yNghiaMacDinh,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        strings.t('Bật cảnh báo SOS', 'Enable SOS Alert'),
                      ),
                      subtitle: Text(
                        strings.t(
                          'Phát còi báo động và rung khi thực hiện cử chỉ này',
                          'Trigger alarm siren and vibration for this gesture',
                        ),
                      ),
                      value: sosEnabled,
                      onChanged: (v) => setDialogState(() => sosEnabled = v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        strings.t('Kích hoạt cử chỉ', 'Gesture Enabled'),
                      ),
                      subtitle: Text(
                        strings.t(
                          'Tắt nếu không muốn đọc khi nhận diện cử chỉ này',
                          'Turn off to ignore this gesture during communication',
                        ),
                      ),
                      value: enabled,
                      onChanged: (v) => setDialogState(() => enabled = v),
                    ),
                  ],
                ),
              ),
              actions: [
                if (item.cauHinh != null)
                  TextButton(
                    onPressed: () => Navigator.pop(dialogCtx, 'reset'),
                    child: Text(strings.t('Mặc định', 'Reset')),
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(dialogCtx, 'cancel'),
                  child: Text(strings.t('Hủy', 'Cancel')),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogCtx, 'save'),
                  child: Text(strings.t('Lưu', 'Save')),
                ),
              ],
            );
          },
        );
      },
    );

    final customPhrase = phraseCtrl.text;
    phraseCtrl.dispose();

    if (result == 'save') {
      try {
        await _service.saveGestureConfig(
          maKyHieu: signId,
          cauThoaiTuyChinh: customPhrase,
          batCanhBaoSOS: sosEnabled,
          trangThaiSuDung: enabled,
        );
        await _loadData();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              strings.t('Đã lưu tùy chỉnh cử chỉ.', 'Gesture settings saved.'),
            ),
          ),
        );
      } catch (e) {
        debugPrint('Lưu tùy chỉnh cử chỉ thất bại: $e');
      }
    } else if (result == 'reset') {
      try {
        await _service.resetGestureConfig(signId);
        await _loadData();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              strings.t('Đã khôi phục mặc định.', 'Restored default settings.'),
            ),
          ),
        );
      } catch (e) {
        debugPrint('Khôi phục cử chỉ thất bại: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final isTablet = isTabletLayout(context);
    final user = Session.instance.currentUser;

    AppSettingsProvider? settings;
    try {
      settings = context.watch<AppSettingsProvider>();
    } catch (_) {
      settings = null;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.accountTitle),
        actions: const [QuickSettingsActions()],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: isTablet ? 860 : double.infinity,
          ),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // --- Thông tin tài khoản ---
              Text(
                strings.profileSection,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    children: [
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: theme.colorScheme.primaryContainer,
                          child: const Icon(Icons.person),
                        ),
                        title: Text(
                          user?.hoTen ?? strings.t('Khách', 'Guest'),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        subtitle: Text(
                          '${user?.email ?? 'guest@handspeak.local'} • ${user?.vaiTro ?? 'USER'}',
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: _isGuest
                            ? Row(
                                children: [
                                  Expanded(
                                    child: FilledButton.icon(
                                      onPressed: () => _openAuthDialog(
                                        strings,
                                        isRegister: false,
                                      ),
                                      icon: const Icon(Icons.login),
                                      label: Text(
                                        strings.t('Đăng nhập', 'Sign In'),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () => _openAuthDialog(
                                        strings,
                                        isRegister: true,
                                      ),
                                      icon: const Icon(Icons.person_add),
                                      label: Text(
                                        strings.t('Đăng ký', 'Register'),
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  onPressed: () => _logout(strings),
                                  icon: const Icon(Icons.logout),
                                  label: Text(
                                    strings.t('Đăng xuất', 'Sign Out'),
                                  ),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // --- Giao diện & Ngôn ngữ ---
              Text(
                strings.appearanceSection,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      secondary: Icon(
                        settings?.isDarkMode == true
                            ? Icons.dark_mode
                            : Icons.light_mode,
                      ),
                      title: Text(strings.darkModeLabel),
                      value: settings?.isDarkMode ?? false,
                      onChanged: settings == null
                          ? null
                          : (val) => settings!.setThemeMode(
                                val ? ThemeMode.dark : ThemeMode.light,
                              ),
                    ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          const Icon(Icons.language),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Text(
                              strings.languageLabel,
                              style: theme.textTheme.bodyLarge,
                            ),
                          ),
                          SegmentedButton<AppLanguage>(
                            segments: const [
                              ButtonSegment(
                                value: AppLanguage.vi,
                                label: Text('Tiếng Việt'),
                              ),
                              ButtonSegment(
                                value: AppLanguage.en,
                                label: Text('English'),
                              ),
                            ],
                            selected: {settings?.language ?? AppLanguage.vi},
                            onSelectionChanged: settings == null
                                ? null
                                : (selected) =>
                                    settings!.setLanguage(selected.first),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // --- Tốc độ giọng đọc TTS ---
              Text(
                strings.ttsRateLabel,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.speed),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Slider(
                              value: _speechRate,
                              min: 0.2,
                              max: 1.0,
                              divisions: 8,
                              label: _speechRate.toStringAsFixed(1),
                              onChanged: (v) =>
                                  setState(() => _speechRate = v),
                              onChangeEnd: (v) =>
                                  _service.updateSpeechRate(v),
                            ),
                          ),
                          Text(
                            '${_speechRate.toStringAsFixed(1)}x',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed:
                              _testingVoice ? null : () => _testVoice(strings),
                          icon: const Icon(Icons.volume_up),
                          label: Text(strings.testVoiceBtn),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // --- Tùy chỉnh câu thoại & SOS cho 9 cử chỉ AI ---
              Text(
                strings.t(
                  'Tùy chỉnh cử chỉ AI',
                  'Customize AI Gestures',
                ),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(strings.customGestureNote, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 8),
              if (_loadingConfigs)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: CircularProgressIndicator(),
                  ),
                )
              else
                Card(
                  child: Column(
                    children: [
                      for (var i = 0; i < _gestureConfigs.length; i++) ...[
                        _buildGestureConfigTile(
                          context,
                          strings,
                          _gestureConfigs[i],
                        ),
                        if (i + 1 < _gestureConfigs.length)
                          const Divider(height: 1),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGestureConfigTile(
    BuildContext context,
    AppStrings strings,
    GestureConfigItem item,
  ) {
    final theme = Theme.of(context);
    final isSos = item.isSosEnabled;
    final isEnabled = item.isEnabled;

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: !isEnabled
            ? theme.colorScheme.surfaceContainerHighest
            : (isSos
                ? const Color(0xFFDC2626)
                : theme.colorScheme.primaryContainer),
        child: Icon(
          isSos ? Icons.warning_amber : Icons.pan_tool_alt,
          color: !isEnabled
              ? theme.colorScheme.onSurfaceVariant
              : (isSos ? Colors.white : theme.colorScheme.onPrimaryContainer),
        ),
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              item.kyHieu.tenKyHieu,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                decoration: isEnabled ? null : TextDecoration.lineThrough,
              ),
            ),
          ),
          if (isSos)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFDC2626),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                'SOS',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
      subtitle: Text(
        isEnabled
            ? item.effectivePhrase
            : '${strings.t('Đã tắt', 'Disabled')} • ${item.effectivePhrase}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: IconButton(
        tooltip: strings.t('Tùy chỉnh cử chỉ', 'Edit gesture'),
        icon: const Icon(Icons.edit_outlined),
        onPressed: () => _openEditGestureDialog(strings, item),
      ),
      onTap: () => _openEditGestureDialog(strings, item),
    );
  }
}
