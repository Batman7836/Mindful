import 'dart:convert';

/// Utility helpers for `.txt` website blocklist import (#187),
/// Edit Mode passphrase hashing (#199), and rolling weekly/monthly time budgets (#320).
class BlocklistParser {
  /// Parses a newline-separated `.txt` or pasted website blocklist (e.g. from PC blockers).
  /// Supports comments (`#` or `//`), hosts-file prefixes (`0.0.0.0 domain.com`),
  /// full URLs (`https://www.reddit.com/r/pics`), and deduplicates results.
  static List<String> parseBlocklistText(String rawText) {
    final result = <String>{};
    for (final rawLine in const LineSplitter().convert(rawText)) {
      var line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#') || line.startsWith('//')) {
        continue;
      }
      // Strip inline comments
      final hashIdx = line.indexOf('#');
      if (hashIdx >= 0) line = line.substring(0, hashIdx).trim();

      // Handle hosts-file lines like "0.0.0.0 example.com" or "127.0.0.1 example.com"
      final parts = line.split(RegExp(r'\s+'));
      if (parts.length >= 2 &&
          (parts.first == '0.0.0.0' ||
              parts.first == '127.0.0.1' ||
              parts.first == '::1')) {
        line = parts[1];
      }

      line = line
          .toLowerCase()
          .replaceFirst(RegExp(r'^https?://'), '')
          .replaceFirst(RegExp(r'^www\.'), '')
          .replaceFirst(RegExp(r'^m\.'), '')
          .replaceAll(RegExp(r'/+$'), '');

      if (line.contains('.') && !line.contains(' ') && line.length >= 3) {
        result.add(line);
      }
    }
    return result.toList();
  }

  /// Deterministic non-reversible FNV-1a 64-bit passphrase hash for local Edit Mode (#199)
  /// without adding third-party crypto dependencies.
  static String hashPassphrase(String passphrase) {
    const int fnvOffset = 0xcbf29ce484222325;
    const int fnvPrime = 0x100000001b3;
    int hash = fnvOffset;
    for (final byte in utf8.encode('mindful_edit_v1:$passphrase')) {
      hash ^= byte;
      hash = (hash * fnvPrime) & 0x7fffffffffffffff;
    }
    return hash.toRadixString(16).padLeft(16, '0');
  }

  /// Calculates remaining budget seconds under daily (0), weekly (1), or monthly (2)
  /// accumulation mode (#320).
  static int computeRemainingBudgetSec({
    required int dailyLimitSec,
    required int periodMode,
    required int periodUsedSec,
    int daysInPeriod = 7,
  }) {
    if (dailyLimitSec <= 0) return 0;
    final totalBudget = switch (periodMode) {
      1 => dailyLimitSec * 7,
      2 => dailyLimitSec * daysInPeriod,
      _ => dailyLimitSec,
    };
    final remaining = totalBudget - periodUsedSec;
    return remaining > 0 ? remaining : 0;
  }
}
