import 'dart:convert';

class TimeWindowRule {
  final int startTodMin;
  final int endTodMin;

  const TimeWindowRule({
    required this.startTodMin,
    required this.endTodMin,
  });

  factory TimeWindowRule.fromJson(Map<String, dynamic> json) => TimeWindowRule(
        startTodMin: (json['startTodMin'] as num?)?.toInt() ?? 0,
        endTodMin: (json['endTodMin'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'startTodMin': startTodMin,
        'endTodMin': endTodMin,
      };
}

class WebsiteRuleModel {
  final String host;
  final int dailyLimitSec;
  final List<TimeWindowRule> activeWindows;
  final bool blockInFocus;
  final bool blockInBedtime;

  const WebsiteRuleModel({
    required this.host,
    this.dailyLimitSec = 0,
    this.activeWindows = const [],
    this.blockInFocus = false,
    this.blockInBedtime = false,
  });

  factory WebsiteRuleModel.fromJson(Map<String, dynamic> json) =>
      WebsiteRuleModel(
        host: (json['host'] as String?) ?? '',
        dailyLimitSec: (json['dailyLimitSec'] as num?)?.toInt() ?? 0,
        activeWindows: (json['activeWindows'] as List<dynamic>? ?? [])
            .map((e) => TimeWindowRule.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        blockInFocus: (json['blockInFocus'] as bool?) ?? false,
        blockInBedtime: (json['blockInBedtime'] as bool?) ?? false,
      );

  Map<String, dynamic> toJson() => {
        'host': host,
        'dailyLimitSec': dailyLimitSec,
        'activeWindows': activeWindows.map((e) => e.toJson()).toList(),
        'blockInFocus': blockInFocus,
        'blockInBedtime': blockInBedtime,
      };
}

class FocusScheduleRule {
  final String label;
  final int startTodMin;
  final int durationMins;
  final List<bool> daysMonToSun;
  final bool enabled;

  const FocusScheduleRule({
    required this.label,
    required this.startTodMin,
    required this.durationMins,
    this.daysMonToSun = const [true, true, true, true, true, false, false],
    this.enabled = true,
  });

  factory FocusScheduleRule.fromJson(Map<String, dynamic> json) =>
      FocusScheduleRule(
        label: (json['label'] as String?) ?? 'Focus',
        startTodMin: (json['startTodMin'] as num?)?.toInt() ?? 540,
        durationMins: (json['durationMins'] as num?)?.toInt() ?? 60,
        daysMonToSun: (json['daysMonToSun'] as List<dynamic>? ??
                [true, true, true, true, true, false, false])
            .map((e) => e == true)
            .toList(),
        enabled: (json['enabled'] as bool?) ?? true,
      );

  Map<String, dynamic> toJson() => {
        'label': label,
        'startTodMin': startTodMin,
        'durationMins': durationMins,
        'daysMonToSun': daysMonToSun,
        'enabled': enabled,
      };
}

class AppAdvancedRule {
  final List<TimeWindowRule> activeWindows;
  final List<bool> scheduleDaysMonToSun;
  final Map<int, int> weekdayTimerSecs; // 0=Mon..6=Sun
  final int timerPeriodMode; // 0=daily, 1=weekly, 2=monthly (#320)
  final int delayToOpenSec; // #334, #317, #302, #242
  final bool requireStartupConfirm; // #347
  final int sessionLimitSec; // #345, #344, #338, #264
  final bool dynamicSessionPrompt; // #345, #338
  final int sessionCooldownSec; // #345
  final int consecutiveLimitSec; // #341
  final int consecutiveBreakSec; // #341
  final int periodicNudgeIntervalSec; // #202

  const AppAdvancedRule({
    this.activeWindows = const [],
    this.scheduleDaysMonToSun = const [true, true, true, true, true, true, true],
    this.weekdayTimerSecs = const {},
    this.timerPeriodMode = 0,
    this.delayToOpenSec = 0,
    this.requireStartupConfirm = false,
    this.sessionLimitSec = 0,
    this.dynamicSessionPrompt = false,
    this.sessionCooldownSec = 0,
    this.consecutiveLimitSec = 0,
    this.consecutiveBreakSec = 0,
    this.periodicNudgeIntervalSec = 0,
  });

  factory AppAdvancedRule.fromJson(Map<String, dynamic> json) => AppAdvancedRule(
        activeWindows: (json['activeWindows'] as List<dynamic>? ?? [])
            .map((e) => TimeWindowRule.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        scheduleDaysMonToSun: (json['scheduleDaysMonToSun'] as List<dynamic>? ??
                [true, true, true, true, true, true, true])
            .map((e) => e == true)
            .toList(),
        weekdayTimerSecs: (json['weekdayTimerSecs'] as Map<String, dynamic>? ?? {})
            .map((k, v) => MapEntry(int.tryParse(k) ?? 0, (v as num?)?.toInt() ?? 0)),
        timerPeriodMode: (json['timerPeriodMode'] as num?)?.toInt() ?? 0,
        delayToOpenSec: (json['delayToOpenSec'] as num?)?.toInt() ?? 0,
        requireStartupConfirm: (json['requireStartupConfirm'] as bool?) ?? false,
        sessionLimitSec: (json['sessionLimitSec'] as num?)?.toInt() ?? 0,
        dynamicSessionPrompt: (json['dynamicSessionPrompt'] as bool?) ?? false,
        sessionCooldownSec: (json['sessionCooldownSec'] as num?)?.toInt() ?? 0,
        consecutiveLimitSec: (json['consecutiveLimitSec'] as num?)?.toInt() ?? 0,
        consecutiveBreakSec: (json['consecutiveBreakSec'] as num?)?.toInt() ?? 0,
        periodicNudgeIntervalSec:
            (json['periodicNudgeIntervalSec'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'activeWindows': activeWindows.map((e) => e.toJson()).toList(),
        'scheduleDaysMonToSun': scheduleDaysMonToSun,
        'weekdayTimerSecs':
            weekdayTimerSecs.map((k, v) => MapEntry(k.toString(), v)),
        'timerPeriodMode': timerPeriodMode,
        'delayToOpenSec': delayToOpenSec,
        'requireStartupConfirm': requireStartupConfirm,
        'sessionLimitSec': sessionLimitSec,
        'dynamicSessionPrompt': dynamicSessionPrompt,
        'sessionCooldownSec': sessionCooldownSec,
        'consecutiveLimitSec': consecutiveLimitSec,
        'consecutiveBreakSec': consecutiveBreakSec,
        'periodicNudgeIntervalSec': periodicNudgeIntervalSec,
      };
}

/// Unified modular configuration model for all Phase 5 enhancements.
class AdvancedConfigModel {
  // Scheduling (#184, #331, #340, #255, #217, #316, #312, #76, #320)
  final int dayResetTodMinutes;
  final Map<String, AppAdvancedRule> appRules;

  // Friction & Session defaults (#345, #344, #338, #264, #341, #347, #334, #302, #242, #317, #291, #202)
  final int defaultDelayToOpenSec;
  final bool defaultStartupConfirm;
  final int defaultSessionLimitSec;
  final int defaultConsecutiveLimitSec;
  final int defaultConsecutiveBreakSec;
  final int reelsPerHourLimit;

  // Website & In-App Content (#323, #310, #50, #234, #187, #248, #78)
  final List<String> blockedKeywords;
  final List<WebsiteRuleModel> websiteRules;
  final bool blockWhatsAppUpdates;
  final bool blockLineVoom;

  // Accountability & System (#349, #199, #346, #325, #274, #249, #183)
  final bool editModeEnabled;
  final String editModePassphraseHash;
  final bool lockSettingsAndSchedules;
  final int newAppPolicyMode; // 0=off, 1=blockImmediately, 2=applyDefaultTimer
  final int newAppDefaultTimerSec;
  final bool blockNewAppInstalls;
  final int emergencyDurationSec;
  final int emergencyMaxPasses;
  final bool disableEmergencyMode;
  final List<String> emergencyAllowedApps;

  // Focus enhancements (#297, #243, #237, #194, #337, #214, #326)
  final List<FocusScheduleRule> focusSchedules;
  final int focusBreakDurationSec;
  final bool screensaverMode;
  final bool focusAllowOnlySelectedApps;
  final String focusCustomTag;
  final String focusGoalIntent;

  // UI & Appearance (#277, #274, #272, #311, #228, #186, #160)
  final bool disableVibration;
  final bool disableQuotes;
  final bool disableAnimations;
  final String customBlockMessage;
  final bool hideFromRecents;
  final String fontFamily;
  final bool overlayAccentSync;
  final int overlayAccentColorArgb;

  // Context-Aware & Self-Hosted Sync (#45, #226)
  final List<String> wifiLocationBlockedSsids;
  final bool wifiBlockWhenOff;
  final String syncServerUrl;
  final String syncAuthToken;
  final bool autoSyncEnabled;

  const AdvancedConfigModel({
    this.dayResetTodMinutes = 0,
    this.appRules = const {},
    this.defaultDelayToOpenSec = 0,
    this.defaultStartupConfirm = false,
    this.defaultSessionLimitSec = 0,
    this.defaultConsecutiveLimitSec = 0,
    this.defaultConsecutiveBreakSec = 0,
    this.reelsPerHourLimit = 0,
    this.blockedKeywords = const [],
    this.websiteRules = const [],
    this.blockWhatsAppUpdates = false,
    this.blockLineVoom = false,
    this.editModeEnabled = false,
    this.editModePassphraseHash = '',
    this.lockSettingsAndSchedules = false,
    this.newAppPolicyMode = 0,
    this.newAppDefaultTimerSec = 900,
    this.blockNewAppInstalls = false,
    this.emergencyDurationSec = 300,
    this.emergencyMaxPasses = 3,
    this.disableEmergencyMode = false,
    this.emergencyAllowedApps = const [],
    this.focusSchedules = const [],
    this.focusBreakDurationSec = 300,
    this.screensaverMode = false,
    this.focusAllowOnlySelectedApps = false,
    this.focusCustomTag = '',
    this.focusGoalIntent = '',
    this.disableVibration = false,
    this.disableQuotes = false,
    this.disableAnimations = false,
    this.customBlockMessage = '',
    this.hideFromRecents = false,
    this.fontFamily = 'Default',
    this.overlayAccentSync = true,
    this.overlayAccentColorArgb = 0,
    this.wifiLocationBlockedSsids = const [],
    this.wifiBlockWhenOff = false,
    this.syncServerUrl = '',
    this.syncAuthToken = '',
    this.autoSyncEnabled = false,
  });

  factory AdvancedConfigModel.fromJsonString(String raw) {
    if (raw.trim().isEmpty || raw.trim() == '{}') {
      return const AdvancedConfigModel();
    }
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return AdvancedConfigModel.fromJson(map);
    } catch (_) {
      return const AdvancedConfigModel();
    }
  }

  factory AdvancedConfigModel.fromJson(Map<String, dynamic> j) =>
      AdvancedConfigModel(
        dayResetTodMinutes: (j['dayResetTodMinutes'] as num?)?.toInt() ?? 0,
        appRules: (j['appRules'] as Map<String, dynamic>? ?? {}).map(
          (k, v) => MapEntry(
            k,
            AppAdvancedRule.fromJson(Map<String, dynamic>.from(v as Map)),
          ),
        ),
        defaultDelayToOpenSec:
            (j['defaultDelayToOpenSec'] as num?)?.toInt() ?? 0,
        defaultStartupConfirm: (j['defaultStartupConfirm'] as bool?) ?? false,
        defaultSessionLimitSec:
            (j['defaultSessionLimitSec'] as num?)?.toInt() ?? 0,
        defaultConsecutiveLimitSec:
            (j['defaultConsecutiveLimitSec'] as num?)?.toInt() ?? 0,
        defaultConsecutiveBreakSec:
            (j['defaultConsecutiveBreakSec'] as num?)?.toInt() ?? 0,
        reelsPerHourLimit: (j['reelsPerHourLimit'] as num?)?.toInt() ?? 0,
        blockedKeywords: (j['blockedKeywords'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList(),
        websiteRules: (j['websiteRules'] as List<dynamic>? ?? [])
            .map((e) => WebsiteRuleModel.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        blockWhatsAppUpdates: (j['blockWhatsAppUpdates'] as bool?) ?? false,
        blockLineVoom: (j['blockLineVoom'] as bool?) ?? false,
        editModeEnabled: (j['editModeEnabled'] as bool?) ?? false,
        editModePassphraseHash: (j['editModePassphraseHash'] as String?) ?? '',
        lockSettingsAndSchedules:
            (j['lockSettingsAndSchedules'] as bool?) ?? false,
        newAppPolicyMode: (j['newAppPolicyMode'] as num?)?.toInt() ?? 0,
        newAppDefaultTimerSec:
            (j['newAppDefaultTimerSec'] as num?)?.toInt() ?? 900,
        blockNewAppInstalls: (j['blockNewAppInstalls'] as bool?) ?? false,
        emergencyDurationSec:
            (j['emergencyDurationSec'] as num?)?.toInt() ?? 300,
        emergencyMaxPasses: (j['emergencyMaxPasses'] as num?)?.toInt() ?? 3,
        disableEmergencyMode: (j['disableEmergencyMode'] as bool?) ?? false,
        emergencyAllowedApps:
            (j['emergencyAllowedApps'] as List<dynamic>? ?? [])
                .map((e) => e.toString())
                .toList(),
        focusSchedules: (j['focusSchedules'] as List<dynamic>? ?? [])
            .map((e) => FocusScheduleRule.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        focusBreakDurationSec:
            (j['focusBreakDurationSec'] as num?)?.toInt() ?? 300,
        screensaverMode: (j['screensaverMode'] as bool?) ?? false,
        focusAllowOnlySelectedApps:
            (j['focusAllowOnlySelectedApps'] as bool?) ?? false,
        focusCustomTag: (j['focusCustomTag'] as String?) ?? '',
        focusGoalIntent: (j['focusGoalIntent'] as String?) ?? '',
        disableVibration: (j['disableVibration'] as bool?) ?? false,
        disableQuotes: (j['disableQuotes'] as bool?) ?? false,
        disableAnimations: (j['disableAnimations'] as bool?) ?? false,
        customBlockMessage: (j['customBlockMessage'] as String?) ?? '',
        hideFromRecents: (j['hideFromRecents'] as bool?) ?? false,
        fontFamily: (j['fontFamily'] as String?) ?? 'Default',
        overlayAccentSync: (j['overlayAccentSync'] as bool?) ?? true,
        overlayAccentColorArgb:
            (j['overlayAccentColorArgb'] as num?)?.toInt() ?? 0,
        wifiLocationBlockedSsids:
            (j['wifiLocationBlockedSsids'] as List<dynamic>? ?? [])
                .map((e) => e.toString())
                .toList(),
        wifiBlockWhenOff: (j['wifiBlockWhenOff'] as bool?) ?? false,
        syncServerUrl: (j['syncServerUrl'] as String?) ?? '',
        syncAuthToken: (j['syncAuthToken'] as String?) ?? '',
        autoSyncEnabled: (j['autoSyncEnabled'] as bool?) ?? false,
      );

  Map<String, dynamic> toJson() => {
        'dayResetTodMinutes': dayResetTodMinutes,
        'appRules': appRules.map((k, v) => MapEntry(k, v.toJson())),
        'defaultDelayToOpenSec': defaultDelayToOpenSec,
        'defaultStartupConfirm': defaultStartupConfirm,
        'defaultSessionLimitSec': defaultSessionLimitSec,
        'defaultConsecutiveLimitSec': defaultConsecutiveLimitSec,
        'defaultConsecutiveBreakSec': defaultConsecutiveBreakSec,
        'reelsPerHourLimit': reelsPerHourLimit,
        'blockedKeywords': blockedKeywords,
        'websiteRules': websiteRules.map((e) => e.toJson()).toList(),
        'blockWhatsAppUpdates': blockWhatsAppUpdates,
        'blockLineVoom': blockLineVoom,
        'editModeEnabled': editModeEnabled,
        'editModePassphraseHash': editModePassphraseHash,
        'lockSettingsAndSchedules': lockSettingsAndSchedules,
        'newAppPolicyMode': newAppPolicyMode,
        'newAppDefaultTimerSec': newAppDefaultTimerSec,
        'blockNewAppInstalls': blockNewAppInstalls,
        'emergencyDurationSec': emergencyDurationSec,
        'emergencyMaxPasses': emergencyMaxPasses,
        'disableEmergencyMode': disableEmergencyMode,
        'emergencyAllowedApps': emergencyAllowedApps,
        'focusSchedules': focusSchedules.map((e) => e.toJson()).toList(),
        'focusBreakDurationSec': focusBreakDurationSec,
        'screensaverMode': screensaverMode,
        'focusAllowOnlySelectedApps': focusAllowOnlySelectedApps,
        'focusCustomTag': focusCustomTag,
        'focusGoalIntent': focusGoalIntent,
        'disableVibration': disableVibration,
        'disableQuotes': disableQuotes,
        'disableAnimations': disableAnimations,
        'customBlockMessage': customBlockMessage,
        'hideFromRecents': hideFromRecents,
        'fontFamily': fontFamily,
        'overlayAccentSync': overlayAccentSync,
        'overlayAccentColorArgb': overlayAccentColorArgb,
        'wifiLocationBlockedSsids': wifiLocationBlockedSsids,
        'wifiBlockWhenOff': wifiBlockWhenOff,
        'syncServerUrl': syncServerUrl,
        'syncAuthToken': syncAuthToken,
        'autoSyncEnabled': autoSyncEnabled,
      };

  String toJsonString() => jsonEncode(toJson());

  AdvancedConfigModel copyWith({
    int? dayResetTodMinutes,
    Map<String, AppAdvancedRule>? appRules,
    int? defaultDelayToOpenSec,
    bool? defaultStartupConfirm,
    int? defaultSessionLimitSec,
    int? defaultConsecutiveLimitSec,
    int? defaultConsecutiveBreakSec,
    int? reelsPerHourLimit,
    List<String>? blockedKeywords,
    List<WebsiteRuleModel>? websiteRules,
    bool? blockWhatsAppUpdates,
    bool? blockLineVoom,
    bool? editModeEnabled,
    String? editModePassphraseHash,
    bool? lockSettingsAndSchedules,
    int? newAppPolicyMode,
    int? newAppDefaultTimerSec,
    bool? blockNewAppInstalls,
    int? emergencyDurationSec,
    int? emergencyMaxPasses,
    bool? disableEmergencyMode,
    List<String>? emergencyAllowedApps,
    List<FocusScheduleRule>? focusSchedules,
    int? focusBreakDurationSec,
    bool? screensaverMode,
    bool? focusAllowOnlySelectedApps,
    String? focusCustomTag,
    String? focusGoalIntent,
    bool? disableVibration,
    bool? disableQuotes,
    bool? disableAnimations,
    String? customBlockMessage,
    bool? hideFromRecents,
    String? fontFamily,
    bool? overlayAccentSync,
    int? overlayAccentColorArgb,
    List<String>? wifiLocationBlockedSsids,
    bool? wifiBlockWhenOff,
    String? syncServerUrl,
    String? syncAuthToken,
    bool? autoSyncEnabled,
  }) =>
      AdvancedConfigModel(
        dayResetTodMinutes: dayResetTodMinutes ?? this.dayResetTodMinutes,
        appRules: appRules ?? this.appRules,
        defaultDelayToOpenSec:
            defaultDelayToOpenSec ?? this.defaultDelayToOpenSec,
        defaultStartupConfirm:
            defaultStartupConfirm ?? this.defaultStartupConfirm,
        defaultSessionLimitSec:
            defaultSessionLimitSec ?? this.defaultSessionLimitSec,
        defaultConsecutiveLimitSec:
            defaultConsecutiveLimitSec ?? this.defaultConsecutiveLimitSec,
        defaultConsecutiveBreakSec:
            defaultConsecutiveBreakSec ?? this.defaultConsecutiveBreakSec,
        reelsPerHourLimit: reelsPerHourLimit ?? this.reelsPerHourLimit,
        blockedKeywords: blockedKeywords ?? this.blockedKeywords,
        websiteRules: websiteRules ?? this.websiteRules,
        blockWhatsAppUpdates: blockWhatsAppUpdates ?? this.blockWhatsAppUpdates,
        blockLineVoom: blockLineVoom ?? this.blockLineVoom,
        editModeEnabled: editModeEnabled ?? this.editModeEnabled,
        editModePassphraseHash:
            editModePassphraseHash ?? this.editModePassphraseHash,
        lockSettingsAndSchedules:
            lockSettingsAndSchedules ?? this.lockSettingsAndSchedules,
        newAppPolicyMode: newAppPolicyMode ?? this.newAppPolicyMode,
        newAppDefaultTimerSec:
            newAppDefaultTimerSec ?? this.newAppDefaultTimerSec,
        blockNewAppInstalls: blockNewAppInstalls ?? this.blockNewAppInstalls,
        emergencyDurationSec: emergencyDurationSec ?? this.emergencyDurationSec,
        emergencyMaxPasses: emergencyMaxPasses ?? this.emergencyMaxPasses,
        disableEmergencyMode: disableEmergencyMode ?? this.disableEmergencyMode,
        emergencyAllowedApps: emergencyAllowedApps ?? this.emergencyAllowedApps,
        focusSchedules: focusSchedules ?? this.focusSchedules,
        focusBreakDurationSec:
            focusBreakDurationSec ?? this.focusBreakDurationSec,
        screensaverMode: screensaverMode ?? this.screensaverMode,
        focusAllowOnlySelectedApps:
            focusAllowOnlySelectedApps ?? this.focusAllowOnlySelectedApps,
        focusCustomTag: focusCustomTag ?? this.focusCustomTag,
        focusGoalIntent: focusGoalIntent ?? this.focusGoalIntent,
        disableVibration: disableVibration ?? this.disableVibration,
        disableQuotes: disableQuotes ?? this.disableQuotes,
        disableAnimations: disableAnimations ?? this.disableAnimations,
        customBlockMessage: customBlockMessage ?? this.customBlockMessage,
        hideFromRecents: hideFromRecents ?? this.hideFromRecents,
        fontFamily: fontFamily ?? this.fontFamily,
        overlayAccentSync: overlayAccentSync ?? this.overlayAccentSync,
        overlayAccentColorArgb:
            overlayAccentColorArgb ?? this.overlayAccentColorArgb,
        wifiLocationBlockedSsids:
            wifiLocationBlockedSsids ?? this.wifiLocationBlockedSsids,
        wifiBlockWhenOff: wifiBlockWhenOff ?? this.wifiBlockWhenOff,
        syncServerUrl: syncServerUrl ?? this.syncServerUrl,
        syncAuthToken: syncAuthToken ?? this.syncAuthToken,
        autoSyncEnabled: autoSyncEnabled ?? this.autoSyncEnabled,
      );
}
