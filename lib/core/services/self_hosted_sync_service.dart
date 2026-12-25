import 'dart:convert';
import 'dart:io';

/// Optional, privacy-first self-hosted sync client (#226).
/// Pushes/pulls Mindful's JSON configuration snapshot to a user-owned REST or WebDAV endpoint
/// using Dart's built-in [HttpClient] (zero telemetry, zero proprietary cloud SDKs).
class SelfHostedSyncService {
  static Future<(bool success, String message)> pushSnapshot({
    required String serverUrl,
    required String authToken,
    required Map<String, dynamic> payload,
  }) async {
    final uri = Uri.tryParse(serverUrl.trim());
    if (uri == null || !(uri.isScheme('https') || uri.isScheme('http'))) {
      return (false, 'Invalid server URL (must start with http:// or https://)');
    }

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.putUrl(uri);
      req.headers.contentType = ContentType.json;
      if (authToken.trim().isNotEmpty) {
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${authToken.trim()}');
      }
      req.write(jsonEncode({
        'schemaVersion': 12,
        'syncedAt': DateTime.now().toUtc().toIso8601String(),
        'data': payload,
      }));
      final resp = await req.close();
      final body = await utf8.decodeStream(resp);
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        return (true, 'Synced successfully (HTTP ${resp.statusCode})');
      }
      return (false, 'Server returned HTTP ${resp.statusCode}: $body');
    } catch (e) {
      return (false, 'Sync error: $e');
    } finally {
      client.close(force: true);
    }
  }

  static Future<(bool success, Map<String, dynamic>? data, String message)>
      pullSnapshot({
    required String serverUrl,
    required String authToken,
  }) async {
    final uri = Uri.tryParse(serverUrl.trim());
    if (uri == null || !(uri.isScheme('https') || uri.isScheme('http'))) {
      return (false, null, 'Invalid server URL');
    }

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(uri);
      if (authToken.trim().isNotEmpty) {
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${authToken.trim()}');
      }
      final resp = await req.close();
      final body = await utf8.decodeStream(resp);
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final decoded = jsonDecode(body);
        if (decoded is Map<String, dynamic>) {
          final inner = decoded['data'] is Map<String, dynamic>
              ? decoded['data'] as Map<String, dynamic>
              : decoded;
          return (true, inner, 'Pulled snapshot successfully');
        }
        return (false, null, 'Unexpected response payload format');
      }
      return (false, null, 'Server returned HTTP ${resp.statusCode}');
    } catch (e) {
      return (false, null, 'Pull error: $e');
    } finally {
      client.close(force: true);
    }
  }
}
