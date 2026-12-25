import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mindful/core/enums/item_position.dart';
import 'package:mindful/core/extensions/ext_build_context.dart';
import 'package:mindful/core/extensions/ext_num.dart';
import 'package:mindful/core/extensions/ext_widget.dart';
import 'package:mindful/core/services/method_channel_service.dart';
import 'package:mindful/core/services/self_hosted_sync_service.dart';
import 'package:mindful/core/utils/blocklist_parser.dart';
import 'package:mindful/models/advanced_config_model.dart';
import 'package:mindful/providers/system/advanced_config_provider.dart';
import 'package:mindful/ui/common/content_section_header.dart';
import 'package:mindful/ui/common/default_list_tile.dart';
import 'package:mindful/ui/common/sliver_tabs_bottom_padding.dart';
import 'package:mindful/ui/common/styled_text.dart';

class TabAdvanced extends ConsumerStatefulWidget {
  const TabAdvanced({super.key});

  @override
  ConsumerState<TabAdvanced> createState() => _TabAdvancedState();
}

class _TabAdvancedState extends ConsumerState<TabAdvanced> {
  bool _vpnActive = false;

  @override
  void initState() {
    super.initState();
    _refreshVpnStatus();
  }

  Future<void> _refreshVpnStatus() async {
    final active = await MethodChannelService.instance.getVpnStatus();
    if (mounted) setState(() => _vpnActive = active);
  }

  String _formatTod(int todMinutes) {
    final h = (todMinutes ~/ 60) % 24;
    final m = todMinutes % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  Future<void> _pickDayResetTime(AdvancedConfigModel cfg) async {
    final initial = TimeOfDay(
      hour: (cfg.dayResetTodMinutes ~/ 60) % 24,
      minute: cfg.dayResetTodMinutes % 60,
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null) return;
    final mins = picked.hour * 60 + picked.minute;
    await ref
        .read(advancedConfigProvider.notifier)
        .updateConfig((c) => c.copyWith(dayResetTodMinutes: mins));
  }

  Future<void> _pickIntOption({
    required String title,
    required List<int> options,
    required int current,
    required String Function(int) labelBuilder,
    required Future<void> Function(int) onSelected,
  }) async {
    final chosen = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: StyledText(title, fontSize: 18, fontWeight: FontWeight.w600),
        children: options
            .map(
              (v) => SimpleDialogOption(
                onPressed: () => Navigator.of(ctx).pop(v),
                child: Row(
                  children: [
                    Icon(
                      v == current
                          ? FluentIcons.checkmark_circle_20_filled
                          : FluentIcons.circle_20_regular,
                      size: 18,
                    ),
                    12.hBox,
                    StyledText(labelBuilder(v), fontSize: 15),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
    if (chosen != null) await onSelected(chosen);
  }

  Future<void> _promptTextValue({
    required String title,
    required String hint,
    required String initialValue,
    bool obscure = false,
    required Future<void> Function(String) onSave,
  }) async {
    final controller = TextEditingController(text: initialValue);
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: StyledText(title, fontSize: 18, fontWeight: FontWeight.w600),
        content: TextField(
          controller: controller,
          obscureText: obscure,
          decoration: InputDecoration(hintText: hint),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (saved != null) await onSave(saved);
  }

  Future<void> _editCommaList({
    required String title,
    required String hint,
    required List<String> current,
    required Future<void> Function(List<String>) onSave,
  }) async {
    await _promptTextValue(
      title: title,
      hint: hint,
      initialValue: current.join(', '),
      onSave: (val) async {
        final items = val
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toSet()
            .toList();
        await onSave(items);
      },
    );
  }

  Future<void> _manageWebsiteRules(AdvancedConfigModel cfg) async {
    final hostCtrl = TextEditingController();
    final minsCtrl = TextEditingController(text: '30');
    final saved = await showDialog<WebsiteRuleModel>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: StyledText(
          context.locale.advanced_website_rules_title,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: hostCtrl,
              decoration: const InputDecoration(
                labelText: 'Website domain (e.g. youtube.com)',
              ),
            ),
            12.vBox,
            TextField(
              controller: minsCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Daily time limit (minutes)',
              ),
            ),
          ],
        ),
        actions: [
          if (cfg.websiteRules.isNotEmpty)
            TextButton(
              onPressed: () {
                ref
                    .read(advancedConfigProvider.notifier)
                    .updateConfig((c) => c.copyWith(websiteRules: const []));
                Navigator.of(ctx).pop();
              },
              child: const Text('Clear all'),
            ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final host = hostCtrl.text.trim().toLowerCase();
              final mins = int.tryParse(minsCtrl.text.trim()) ?? 0;
              if (host.contains('.') && mins > 0) {
                Navigator.of(ctx).pop(
                  WebsiteRuleModel(host: host, dailyLimitSec: mins * 60),
                );
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
    hostCtrl.dispose();
    minsCtrl.dispose();
    if (saved != null) {
      await ref.read(advancedConfigProvider.notifier).updateConfig(
            (c) => c.copyWith(
              websiteRules: [
                ...c.websiteRules.where((e) => e.host != saved.host),
                saved,
              ],
            ),
          );
    }
  }

  Future<void> _openSelfHostedSyncDialog(AdvancedConfigModel cfg) async {
    final urlCtrl = TextEditingController(text: cfg.syncServerUrl);
    final tokenCtrl = TextEditingController(text: cfg.syncAuthToken);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: StyledText(
          context.locale.advanced_self_hosted_sync_title,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: urlCtrl,
              decoration: const InputDecoration(
                labelText: 'Server URL (https://.../mindful.json)',
              ),
            ),
            12.vBox,
            TextField(
              controller: tokenCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Bearer token (optional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              final url = urlCtrl.text.trim();
              final token = tokenCtrl.text.trim();
              final (ok, data, msg) = await SelfHostedSyncService.pullSnapshot(
                serverUrl: url,
                authToken: token,
              );
              if (ok && data != null) {
                await ref.read(advancedConfigProvider.notifier).updateConfig(
                      (_) => AdvancedConfigModel.fromJson(data).copyWith(
                        syncServerUrl: url,
                        syncAuthToken: token,
                      ),
                    );
              }
              if (ctx.mounted) Navigator.of(ctx).pop();
              if (mounted) context.showSnackAlert(msg);
            },
            child: const Text('Pull'),
          ),
          FilledButton(
            onPressed: () async {
              final url = urlCtrl.text.trim();
              final token = tokenCtrl.text.trim();
              await ref.read(advancedConfigProvider.notifier).updateConfig(
                    (c) => c.copyWith(syncServerUrl: url, syncAuthToken: token),
                  );
              final (_, msg) = await SelfHostedSyncService.pushSnapshot(
                serverUrl: url,
                authToken: token,
                payload: ref.read(advancedConfigProvider).toJson(),
              );
              if (ctx.mounted) Navigator.of(ctx).pop();
              if (mounted) context.showSnackAlert(msg);
            },
            child: const Text('Push'),
          ),
        ],
      ),
    );
    urlCtrl.dispose();
    tokenCtrl.dispose();
  }

  void _showUserManualDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: StyledText(
          context.locale.advanced_user_manual_title,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
        content: const SingleChildScrollView(
          child: StyledText(
            '1. Accessibility & Banking Apps (#343)\n'
            'Mindful uses feedbackGeneric (not spoken TalkBack/VoiceOver flags) to avoid false VoiceOver alerts in banking apps. '
            'However, some banking apps enforce an OS-level security policy that blocks launch whenever ANY Accessibility Service is active. '
            'If your banking app still refuses to open, temporarily pause Accessibility for Mindful or use a work profile.\n\n'
            '2. Anti-Bypass & Monotonic Clock\n'
            'Focus sessions, screen-time tracking, and Tamper Protection windows rely on monotonic boot-aware elapsed time so changing the device clock or uninstalling apps cannot bypass limits.\n\n'
            '3. Scheduling & Friction\n'
            'Configure custom day reset times (e.g., 3:00 AM), delay-to-open countdowns, consecutive usage breaks, per-website limits, keyword filters, and bulk .txt blocklist imports.\n\n'
            '4. Local-First Privacy & Optional Self-Hosted Sync\n'
            'All data stays 100% offline in local SQLite unless you explicitly configure a self-hosted WebDAV/REST endpoint.',
            fontSize: 14,
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cfg = ref.watch(advancedConfigProvider);
    final notifier = ref.read(advancedConfigProvider.notifier);

    final newAppPolicyLabel = switch (cfg.newAppPolicyMode) {
      1 => context.locale.advanced_new_app_policy_block,
      2 => context.locale.advanced_new_app_policy_timer,
      _ => context.locale.advanced_new_app_policy_off,
    };

    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        /// 1. Scheduling & Day Reset
        ContentSectionHeader(
          title: context.locale.advanced_scheduling_heading,
        ).sliver,
        DefaultListTile(
          position: ItemPosition.none,
          leadingIcon: FluentIcons.clock_20_regular,
          titleText: context.locale.advanced_day_reset_title,
          subtitleText: context.locale.advanced_day_reset_subtitle(
            _formatTod(cfg.dayResetTodMinutes),
          ),
          onPressed: () => _pickDayResetTime(cfg),
        ).sliver,

        /// 2. Mindful Friction & Sessions
        ContentSectionHeader(
          title: context.locale.advanced_friction_heading,
        ).sliver,
        DefaultListTile(
          position: ItemPosition.top,
          leadingIcon: FluentIcons.timer_20_regular,
          titleText: context.locale.advanced_delay_to_open_title,
          subtitleText: context.locale
              .advanced_delay_to_open_subtitle(cfg.defaultDelayToOpenSec),
          onPressed: () => _pickIntOption(
            title: context.locale.advanced_delay_to_open_title,
            options: const [0, 5, 10, 15, 20, 30],
            current: cfg.defaultDelayToOpenSec,
            labelBuilder: (s) => s == 0 ? 'Off' : '$s seconds',
            onSelected: (s) =>
                notifier.updateConfig((c) => c.copyWith(defaultDelayToOpenSec: s)),
          ),
        ).sliver,
        DefaultListTile(
          position: ItemPosition.mid,
          leadingIcon: FluentIcons.question_circle_20_regular,
          titleText: context.locale.advanced_startup_confirm_title,
          subtitleText: context.locale.advanced_startup_confirm_subtitle,
          switchValue: cfg.defaultStartupConfirm,
          onPressed: () => notifier.updateConfig(
            (c) => c.copyWith(defaultStartupConfirm: !c.defaultStartupConfirm),
          ),
        ).sliver,
        DefaultListTile(
          position: ItemPosition.mid,
          leadingIcon: FluentIcons.hourglass_20_regular,
          titleText: context.locale.advanced_session_limit_title,
          subtitleText: context.locale
              .advanced_session_limit_subtitle(cfg.defaultSessionLimitSec ~/ 60),
          onPressed: () => _pickIntOption(
            title: context.locale.advanced_session_limit_title,
            options: const [0, 5, 10, 15, 20, 30, 45, 60],
            current: cfg.defaultSessionLimitSec ~/ 60,
            labelBuilder: (m) => m == 0 ? 'Off' : '$m minutes',
            onSelected: (m) => notifier.updateConfig(
              (c) => c.copyWith(defaultSessionLimitSec: m * 60),
            ),
          ),
        ).sliver,
        DefaultListTile(
          position: ItemPosition.mid,
          leadingIcon: FluentIcons.pause_circle_20_regular,
          titleText: context.locale.advanced_consecutive_limit_title,
          subtitleText: context.locale.advanced_consecutive_limit_subtitle(
            cfg.defaultConsecutiveLimitSec ~/ 60,
            cfg.defaultConsecutiveBreakSec ~/ 60,
          ),
          onPressed: () => _pickIntOption(
            title: context.locale.advanced_consecutive_limit_title,
            options: const [0, 30, 45, 60, 90],
            current: cfg.defaultConsecutiveLimitSec ~/ 60,
            labelBuilder: (m) => m == 0 ? 'Off' : '${m}m use -> 15m break',
            onSelected: (m) => notifier.updateConfig(
              (c) => c.copyWith(
                defaultConsecutiveLimitSec: m * 60,
                defaultConsecutiveBreakSec: m == 0 ? 0 : 15 * 60,
              ),
            ),
          ),
        ).sliver,
        DefaultListTile(
          position: ItemPosition.bottom,
          leadingIcon: FluentIcons.video_clip_20_regular,
          titleText: context.locale.advanced_reels_per_hour_title,
          subtitleText: context.locale
              .advanced_reels_per_hour_subtitle(cfg.reelsPerHourLimit),
          onPressed: () => _pickIntOption(
            title: context.locale.advanced_reels_per_hour_title,
            options: const [0, 5, 10, 15, 20, 30],
            current: cfg.reelsPerHourLimit,
            labelBuilder: (n) => n == 0 ? 'Off' : '$n reels / hour',
            onSelected: (n) =>
                notifier.updateConfig((c) => c.copyWith(reelsPerHourLimit: n)),
          ),
        ).sliver,

        /// 3. Granular Content & Websites
        ContentSectionHeader(
          title: context.locale.advanced_content_heading,
        ).sliver,
        DefaultListTile(
          position: ItemPosition.top,
          leadingIcon: FluentIcons.chat_20_regular,
          titleText: context.locale.advanced_whatsapp_updates_title,
          subtitleText: context.locale.advanced_whatsapp_updates_subtitle,
          switchValue: cfg.blockWhatsAppUpdates,
          onPressed: () => notifier.updateConfig(
            (c) => c.copyWith(blockWhatsAppUpdates: !c.blockWhatsAppUpdates),
          ),
        ).sliver,
        DefaultListTile(
          position: ItemPosition.mid,
          leadingIcon: FluentIcons.video_prohibited_20_regular,
          titleText: context.locale.advanced_line_voom_title,
          subtitleText: context.locale.advanced_line_voom_subtitle,
          switchValue: cfg.blockLineVoom,
          onPressed: () => notifier.updateConfig(
            (c) => c.copyWith(blockLineVoom: !c.blockLineVoom),
          ),
        ).sliver,
        DefaultListTile(
          position: ItemPosition.mid,
          leadingIcon: FluentIcons.filter_20_regular,
          titleText: context.locale.advanced_keywords_title,
          subtitleText: context.locale
              .advanced_keywords_subtitle(cfg.blockedKeywords.length),
          onPressed: () => _editCommaList(
            title: context.locale.advanced_keywords_title,
            hint: 'e.g. gossip, gambling, shorts',
            current: cfg.blockedKeywords,
            onSave: (list) =>
                notifier.updateConfig((c) => c.copyWith(blockedKeywords: list)),
          ),
        ).sliver,
        DefaultListTile(
          position: ItemPosition.bottom,
          leadingIcon: FluentIcons.globe_clock_20_regular,
          titleText: context.locale.advanced_website_rules_title,
          subtitleText: context.locale
              .advanced_website_rules_subtitle(cfg.websiteRules.length),
          onPressed: () => _manageWebsiteRules(cfg),
        ).sliver,

        /// 4. Accountability & System Controls
        ContentSectionHeader(
          title: context.locale.advanced_accountability_heading,
        ).sliver,
        DefaultListTile(
          position: ItemPosition.top,
          leadingIcon: FluentIcons.apps_add_in_20_regular,
          titleText: context.locale.advanced_new_app_policy_title,
          subtitleText: newAppPolicyLabel,
          onPressed: () => _pickIntOption(
            title: context.locale.advanced_new_app_policy_title,
            options: const [0, 1, 2],
            current: cfg.newAppPolicyMode,
            labelBuilder: (m) => switch (m) {
              1 => context.locale.advanced_new_app_policy_block,
              2 => context.locale.advanced_new_app_policy_timer,
              _ => context.locale.advanced_new_app_policy_off,
            },
            onSelected: (m) =>
                notifier.updateConfig((c) => c.copyWith(newAppPolicyMode: m)),
          ),
        ).sliver,
        DefaultListTile(
          position: ItemPosition.mid,
          leadingIcon: FluentIcons.shield_lock_20_regular,
          titleText: context.locale.advanced_block_installs_title,
          subtitleText: context.locale.advanced_block_installs_subtitle,
          switchValue: cfg.blockNewAppInstalls,
          onPressed: () => notifier.updateConfig(
            (c) => c.copyWith(blockNewAppInstalls: !c.blockNewAppInstalls),
          ),
        ).sliver,
        DefaultListTile(
          position: ItemPosition.mid,
          leadingIcon: FluentIcons.key_20_regular,
          titleText: context.locale.advanced_edit_mode_title,
          subtitleText: context.locale.advanced_edit_mode_subtitle,
          switchValue: cfg.editModeEnabled,
          onPressed: () async {
            if (!cfg.editModeEnabled) {
              await _promptTextValue(
                title: context.locale.advanced_edit_mode_title,
                hint: 'Enter Edit Mode passphrase',
                initialValue: '',
                obscure: true,
                onSave: (pass) async {
                  if (pass.trim().isEmpty) return;
                  await notifier.updateConfig(
                    (c) => c.copyWith(
                      editModeEnabled: true,
                      editModePassphraseHash:
                          BlocklistParser.hashPassphrase(pass.trim()),
                    ),
                  );
                },
              );
            } else {
              await _promptTextValue(
                title: 'Verify passphrase to disable Edit Mode',
                hint: 'Passphrase',
                initialValue: '',
                obscure: true,
                onSave: (pass) async {
                  if (BlocklistParser.hashPassphrase(pass.trim()) ==
                      cfg.editModePassphraseHash) {
                    await notifier.updateConfig(
                      (c) => c.copyWith(
                        editModeEnabled: false,
                        editModePassphraseHash: '',
                      ),
                    );
                  } else if (mounted) {
                    context.showSnackAlert('Incorrect passphrase');
                  }
                },
              );
            }
          },
        ).sliver,
        DefaultListTile(
          position: ItemPosition.mid,
          leadingIcon: FluentIcons.lock_closed_20_regular,
          titleText: context.locale.advanced_lock_schedules_title,
          subtitleText: context.locale.advanced_lock_schedules_subtitle,
          switchValue: cfg.lockSettingsAndSchedules,
          onPressed: () => notifier.updateConfig(
            (c) => c.copyWith(
              lockSettingsAndSchedules: !c.lockSettingsAndSchedules,
            ),
          ),
        ).sliver,
        DefaultListTile(
          position: ItemPosition.mid,
          leadingIcon: FluentIcons.fire_20_regular,
          titleText: context.locale.advanced_emergency_duration_title,
          subtitleText: context.locale
              .advanced_emergency_duration_subtitle(cfg.emergencyDurationSec ~/ 60),
          onPressed: () => _pickIntOption(
            title: context.locale.advanced_emergency_duration_title,
            options: const [1, 2, 5, 10, 15],
            current: cfg.emergencyDurationSec ~/ 60,
            labelBuilder: (m) => '$m minutes',
            onSelected: (m) => notifier.updateConfig(
              (c) => c.copyWith(emergencyDurationSec: m * 60),
            ),
          ),
        ).sliver,
        DefaultListTile(
          position: ItemPosition.mid,
          leadingIcon: FluentIcons.prohibited_20_regular,
          titleText: context.locale.advanced_disable_emergency_title,
          subtitleText: context.locale.advanced_disable_emergency_subtitle,
          switchValue: cfg.disableEmergencyMode,
          onPressed: () => notifier.updateConfig(
            (c) => c.copyWith(disableEmergencyMode: !c.disableEmergencyMode),
          ),
        ).sliver,
        DefaultListTile(
          position: ItemPosition.bottom,
          leadingIcon: FluentIcons.shield_20_regular,
          titleText: context.locale.advanced_vpn_status_title,
          subtitleText: _vpnActive
              ? context.locale.advanced_vpn_status_active
              : context.locale.advanced_vpn_status_inactive,
          onPressed: () async {
            await MethodChannelService.instance.getAndAskVpnPermission(
              askPermissionToo: true,
            );
            await _refreshVpnStatus();
          },
        ).sliver,

        /// 5. Overlay & App Experience
        ContentSectionHeader(
          title: context.locale.advanced_appearance_heading,
        ).sliver,
        DefaultListTile(
          position: ItemPosition.top,
          leadingIcon: FluentIcons.text_quote_20_regular,
          titleText: context.locale.advanced_disable_quotes_title,
          subtitleText: context.locale.advanced_disable_quotes_subtitle,
          switchValue: cfg.disableQuotes,
          onPressed: () => notifier.updateConfig(
            (c) => c.copyWith(disableQuotes: !c.disableQuotes),
          ),
        ).sliver,
        DefaultListTile(
          position: ItemPosition.mid,
          leadingIcon: FluentIcons.edit_20_regular,
          titleText: context.locale.advanced_custom_block_msg_title,
          subtitleText: cfg.customBlockMessage.isNotEmpty
              ? cfg.customBlockMessage
              : context.locale.advanced_custom_block_msg_default,
          onPressed: () => _promptTextValue(
            title: context.locale.advanced_custom_block_msg_title,
            hint: '{app} is blocked. Leave empty for default.',
            initialValue: cfg.customBlockMessage,
            onSave: (msg) => notifier.updateConfig(
              (c) => c.copyWith(customBlockMessage: msg.trim()),
            ),
          ),
        ).sliver,
        DefaultListTile(
          position: ItemPosition.mid,
          leadingIcon: FluentIcons.phone_vibrate_20_regular,
          titleText: context.locale.advanced_disable_vibration_title,
          subtitleText: context.locale.advanced_disable_vibration_subtitle,
          switchValue: cfg.disableVibration,
          onPressed: () => notifier.updateConfig(
            (c) => c.copyWith(disableVibration: !c.disableVibration),
          ),
        ).sliver,
        DefaultListTile(
          position: ItemPosition.mid,
          leadingIcon: FluentIcons.sparkle_20_regular,
          titleText: context.locale.advanced_disable_animations_title,
          subtitleText: context.locale.advanced_disable_animations_subtitle,
          switchValue: cfg.disableAnimations,
          onPressed: () => notifier.updateConfig(
            (c) => c.copyWith(disableAnimations: !c.disableAnimations),
          ),
        ).sliver,
        DefaultListTile(
          position: ItemPosition.mid,
          leadingIcon: FluentIcons.eye_off_20_regular,
          titleText: context.locale.advanced_hide_recents_title,
          subtitleText: context.locale.advanced_hide_recents_subtitle,
          switchValue: cfg.hideFromRecents,
          onPressed: () => notifier.updateConfig(
            (c) => c.copyWith(hideFromRecents: !c.hideFromRecents),
          ),
        ).sliver,
        DefaultListTile(
          position: ItemPosition.mid,
          leadingIcon: FluentIcons.phone_lock_20_regular,
          titleText: context.locale.advanced_screensaver_title,
          subtitleText: context.locale.advanced_screensaver_subtitle,
          switchValue: cfg.screensaverMode,
          onPressed: () => notifier.updateConfig(
            (c) => c.copyWith(screensaverMode: !c.screensaverMode),
          ),
        ).sliver,
        DefaultListTile(
          position: ItemPosition.bottom,
          leadingIcon: FluentIcons.text_font_20_regular,
          titleText: context.locale.advanced_font_title,
          subtitleText: cfg.fontFamily,
          onPressed: () async {
            const fonts = ['Default', 'Poppins', 'Arca Majora', 'Sans-serif'];
            final chosen = await showDialog<String>(
              context: context,
              builder: (ctx) => SimpleDialog(
                title: StyledText(
                  context.locale.advanced_font_title,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
                children: fonts
                    .map(
                      (f) => SimpleDialogOption(
                        onPressed: () => Navigator.of(ctx).pop(f),
                        child: StyledText(f, fontSize: 15),
                      ),
                    )
                    .toList(),
              ),
            );
            if (chosen != null) {
              await notifier.updateConfig((c) => c.copyWith(fontFamily: chosen));
            }
          },
        ).sliver,

        /// 6. Context-Aware, Sync & Help
        ContentSectionHeader(
          title: context.locale.advanced_context_heading,
        ).sliver,
        DefaultListTile(
          position: ItemPosition.top,
          leadingIcon: FluentIcons.wifi_1_20_regular,
          titleText: context.locale.advanced_wifi_blocking_title,
          subtitleText: context.locale
              .advanced_wifi_blocking_subtitle(cfg.wifiLocationBlockedSsids.length),
          onPressed: () => _editCommaList(
            title: context.locale.advanced_wifi_blocking_title,
            hint: 'e.g. Office-WiFi, Campus-5G',
            current: cfg.wifiLocationBlockedSsids,
            onSave: (ssids) => notifier.updateConfig(
              (c) => c.copyWith(wifiLocationBlockedSsids: ssids),
            ),
          ),
        ).sliver,
        DefaultListTile(
          position: ItemPosition.mid,
          leadingIcon: FluentIcons.brain_circuit_20_regular,
          titleText: context.locale.advanced_focus_intent_title,
          subtitleText: cfg.focusGoalIntent.isNotEmpty
              ? cfg.focusGoalIntent
              : context.locale.advanced_focus_intent_empty,
          onPressed: () => _promptTextValue(
            title: context.locale.advanced_focus_intent_title,
            hint: 'e.g. Quantum Physics, Flutter docs',
            initialValue: cfg.focusGoalIntent,
            onSave: (goal) => notifier.updateConfig(
              (c) => c.copyWith(focusGoalIntent: goal.trim()),
            ),
          ),
        ).sliver,
        DefaultListTile(
          position: ItemPosition.mid,
          leadingIcon: FluentIcons.cloud_sync_20_regular,
          titleText: context.locale.advanced_self_hosted_sync_title,
          subtitleText: cfg.syncServerUrl.isNotEmpty
              ? cfg.syncServerUrl
              : context.locale.advanced_self_hosted_sync_subtitle,
          onPressed: () => _openSelfHostedSyncDialog(cfg),
        ).sliver,
        DefaultListTile(
          position: ItemPosition.bottom,
          leadingIcon: FluentIcons.book_question_mark_20_regular,
          titleText: context.locale.advanced_user_manual_title,
          subtitleText: context.locale.advanced_user_manual_subtitle,
          onPressed: _showUserManualDialog,
        ).sliver,

        const SliverTabsBottomPadding(),
      ],
    );
  }
}
