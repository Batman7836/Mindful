import 'package:flutter_test/flutter_test.dart';
import 'package:mindful/core/utils/blocklist_parser.dart';
import 'package:mindful/models/advanced_config_model.dart';

void main() {
  group('BlocklistParser (.txt website import #187)', () {
    test('parses domains, hosts-file lines, paths, comments and deduplicates', () {
      const sample = '''
# PC blocker export
bored.com
https://www.reddit.com/r/pics/
0.0.0.0   tracking.example.org # inline comment
m.instagram.com
bored.com
// ignored comment
invalid line with spaces
''';
      final parsed = BlocklistParser.parseBlocklistText(sample);
      expect(
        parsed,
        equals([
          'bored.com',
          'reddit.com/r/pics',
          'tracking.example.org',
          'instagram.com',
        ]),
      );
    });
  });

  group('Edit Mode passphrase hash (#199)', () {
    test('produces deterministic hex digest and distinguishes different inputs', () {
      final h1 = BlocklistParser.hashPassphrase('stay-focused');
      final h2 = BlocklistParser.hashPassphrase('stay-focused');
      final h3 = BlocklistParser.hashPassphrase('different-pass');

      expect(h1, equals(h2));
      expect(h1, isNot(equals(h3)));
      expect(h1.length, 16);
    });
  });

  group('Rolling daily/weekly/monthly timer budgets (#320)', () {
    test('accumulates unused allowance in weekly and monthly modes', () {
      // 15 min/day = 900s -> weekly budget = 6300s
      expect(
        BlocklistParser.computeRemainingBudgetSec(
          dailyLimitSec: 900,
          periodMode: 1,
          periodUsedSec: 1800,
        ),
        4500,
      );
      // Monthly (30 days): 900 * 30 = 27000s
      expect(
        BlocklistParser.computeRemainingBudgetSec(
          dailyLimitSec: 900,
          periodMode: 2,
          periodUsedSec: 2000,
          daysInPeriod: 30,
        ),
        25000,
      );
    });
  });

  group('AdvancedConfigModel round-trip JSON serialization', () {
    test('preserves all Phase 5 fields cleanly', () {
      const original = AdvancedConfigModel(
        dayResetTodMinutes: 180,
        defaultDelayToOpenSec: 15,
        defaultStartupConfirm: true,
        defaultSessionLimitSec: 600,
        defaultConsecutiveLimitSec: 3600,
        defaultConsecutiveBreakSec: 900,
        reelsPerHourLimit: 10,
        blockedKeywords: ['gossip', 'gambling'],
        websiteRules: [
          WebsiteRuleModel(
            host: 'youtube.com',
            dailyLimitSec: 1800,
            activeWindows: [TimeWindowRule(startTodMin: 420, endTodMin: 540)],
          ),
        ],
        blockWhatsAppUpdates: true,
        blockLineVoom: true,
        newAppPolicyMode: 1,
        blockNewAppInstalls: true,
        emergencyDurationSec: 120,
        disableEmergencyMode: true,
        disableQuotes: true,
        customBlockMessage: '{app} is paused',
        disableVibration: true,
        disableAnimations: true,
        hideFromRecents: true,
        screensaverMode: true,
        fontFamily: 'Poppins',
        wifiLocationBlockedSsids: ['Office-WiFi'],
        focusGoalIntent: 'Quantum Physics',
        syncServerUrl: 'https://sync.example.com/mindful.json',
      );

      final decoded = AdvancedConfigModel.fromJsonString(original.toJsonString());
      expect(decoded.dayResetTodMinutes, 180);
      expect(decoded.defaultDelayToOpenSec, 15);
      expect(decoded.defaultStartupConfirm, isTrue);
      expect(decoded.reelsPerHourLimit, 10);
      expect(decoded.blockedKeywords, ['gossip', 'gambling']);
      expect(decoded.websiteRules.length, 1);
      expect(decoded.websiteRules.first.host, 'youtube.com');
      expect(decoded.blockWhatsAppUpdates, isTrue);
      expect(decoded.blockLineVoom, isTrue);
      expect(decoded.newAppPolicyMode, 1);
      expect(decoded.emergencyDurationSec, 120);
      expect(decoded.disableQuotes, isTrue);
      expect(decoded.customBlockMessage, '{app} is paused');
      expect(decoded.hideFromRecents, isTrue);
      expect(decoded.fontFamily, 'Poppins');
      expect(decoded.wifiLocationBlockedSsids, ['Office-WiFi']);
      expect(decoded.focusGoalIntent, 'Quantum Physics');
      expect(decoded.syncServerUrl, 'https://sync.example.com/mindful.json');
    });
  });
}
