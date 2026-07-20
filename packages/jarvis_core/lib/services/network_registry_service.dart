import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/network_device.dart';

/// Talks to the `/jarvis-network/*` n8n workflows, which own device
/// identification (MAC vendor lookup + manufacturer/protocol research) and
/// Supabase storage. Control commands do NOT go through this service - see
/// DeviceControlService, since n8n's remote host can't reach LAN devices.
class NetworkRegistryService {
  static const String _base = 'http://63.250.60.211:5678/webhook';

  final http.Client _client;
  NetworkRegistryService({http.Client? client}) : _client = client ?? http.Client();

  /// Sends freshly-scanned devices for identification (MAC vendor lookup,
  /// protocol/capability reconciliation) and Supabase upsert. Returns the
  /// same devices enriched with whatever n8n/Supabase filled in
  /// (manufacturer, a Supabase id, possibly a refined protocol/capabilities
  /// if the scan's own fingerprint was inconclusive).
  Future<List<NetworkDevice>> identify(List<NetworkDevice> scanned, {bool fullControl = false}) async {
    final res = await _client
        .post(
          Uri.parse('$_base/jarvis-network/identify'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'devices': scanned.map((d) => d.toJson()).toList(),
            // When true, n8n attempts to research + wire up support for
            // unrecognized manufacturers immediately via the self-update
            // pipeline instead of only notifying - see NetworkIntentService's
            // "FULL CONTROL" toggle.
            'fullControl': fullControl,
          }),
        )
        .timeout(const Duration(seconds: 45));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw NetworkRegistryException('Device identification returned ${res.statusCode}');
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final devices = (decoded['devices'] as List<dynamic>? ?? []);
    return devices.map((d) => NetworkDevice.fromJson(d as Map<String, dynamic>)).toList();
  }

  /// The full known-device list from Supabase, for "what devices do I have".
  Future<List<NetworkDevice>> listDevices() async {
    final res = await _client
        .get(Uri.parse('$_base/jarvis-network/devices'))
        .timeout(const Duration(seconds: 15));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw NetworkRegistryException('Device list returned ${res.statusCode}');
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final devices = (decoded['devices'] as List<dynamic>? ?? []);
    return devices.map((d) => NetworkDevice.fromJson(d as Map<String, dynamic>)).toList();
  }

  void dispose() => _client.close();
}

class NetworkRegistryException implements Exception {
  final String message;
  NetworkRegistryException(this.message);
  @override
  String toString() => message;
}
