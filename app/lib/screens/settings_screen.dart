import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../services/theme_store.dart';
import '../update/update_dialog.dart';
import '../update/update_service.dart';

/// 설정 — 테마 선택, 앱 정보/업데이트 확인
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _version = '';
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((info) {
      if (mounted) {
        setState(() => _version = '${info.version} (${info.buildNumber})');
      }
    });
  }

  Future<void> _checkUpdate() async {
    if (_checking) return;
    setState(() => _checking = true);
    try {
      final info = await UpdateService().checkForUpdate();
      if (!mounted) return;
      if (info == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('최신 버전을 사용 중입니다'),
            duration: Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        await showUpdateDialog(context, info);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('업데이트 확인에 실패했습니다'),
            duration: Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        title: Text('설정', style: theme.textTheme.titleMedium),
        centerTitle: false,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          _sectionLabel(theme, '테마'),
          _card(
            theme,
            child: ValueListenableBuilder<ThemeMode>(
              valueListenable: ThemeStore.instance,
              builder: (context, mode, _) => Column(
                children: [
                  _themeOption(theme, mode, ThemeMode.system, '시스템 설정 따르기'),
                  _divider(theme),
                  _themeOption(theme, mode, ThemeMode.light, '라이트'),
                  _divider(theme),
                  _themeOption(theme, mode, ThemeMode.dark, '다크'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          _sectionLabel(theme, '앱 정보'),
          _card(
            theme,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Text('버전', style: theme.textTheme.bodyMedium),
                      const Spacer(),
                      Text(
                        _version,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                _divider(theme),
                InkWell(
                  onTap: _checkUpdate,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Text('업데이트 확인', style: theme.textTheme.bodyMedium),
                        const Spacer(),
                        if (_checking)
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        else
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                            color: theme.colorScheme.outlineVariant,
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(ThemeData theme, String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        text,
        style: theme.textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      ),
    );
  }

  Widget _card(ThemeData theme, {required Widget child}) {
    // Container는 InkWell 잉크를 못 자름 — Material이어야 리플이 라운드 안에 갇힌다
    return Material(
      color: theme.scaffoldBackgroundColor,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }

  Widget _divider(ThemeData theme) => Divider(
    height: 1,
    indent: 16,
    endIndent: 16,
    color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
  );

  Widget _themeOption(
    ThemeData theme,
    ThemeMode current,
    ThemeMode mode,
    String label,
  ) {
    final selected = current == mode;
    return InkWell(
      onTap: () => ThemeStore.instance.set(mode),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Text(label, style: theme.textTheme.bodyMedium),
            const Spacer(),
            if (selected)
              Icon(
                Icons.check_rounded,
                size: 20,
                color: theme.colorScheme.primary,
              ),
          ],
        ),
      ),
    );
  }
}
