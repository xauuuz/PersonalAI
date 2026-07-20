import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/network_device.dart';

/// Sends control commands to devices over the LAN. This deliberately never
/// talks to n8n - n8n runs on a remote VPS that can't reach local subnet
/// addresses like 192.168.x.x, so control has to happen from whichever
/// device (phone/PC) is actually on the network.
///
/// Real, working control: Philips Hue, TP-Link Kasa, generic HTTP REST.
/// Chromecast (CastV2 is TLS+protobuf), Samsung Tizen and LG webOS TVs
/// (each with their own proprietary pairing handshake) and UPnP/MQTT are
/// detected and tracked but throw UnimplementedProtocolException here -
/// each of those is a substantial standalone protocol implementation.
class DeviceControlService {
  final http.Client _client;
  DeviceControlService({http.Client? client}) : _client = client ?? http.Client();

  Future<void> setOn(NetworkDevice device, bool on) async {
    switch (device.protocol) {
      case DeviceProtocol.hue:
        await _hueGroupAction(device.ip, _hueUsername(device), {'on': on});
        return;
      case DeviceProtocol.kasa:
        await _kasaCommand(device.ip, {
          'system': {
            'set_relay_state': {'state': on ? 1 : 0}
          }
        });
        return;
      case DeviceProtocol.genericHttp:
        await _genericHttpCommand(device, 'power', on ? 'on' : 'off');
        return;
      case DeviceProtocol.cast:
      case DeviceProtocol.samsungTv:
      case DeviceProtocol.lgWebos:
      case DeviceProtocol.upnp:
      case DeviceProtocol.mqtt:
      case DeviceProtocol.unknown:
        throw UnimplementedProtocolException(
          device.protocol,
          '${device.name} is tracked but control for ${deviceProtocolToString(device.protocol)} '
          "devices isn't implemented yet.",
        );
    }
  }

  /// value is 0-100 for brightness/volume depending on device capability.
  Future<void> setLevel(NetworkDevice device, String capability, int value) async {
    final clamped = value.clamp(0, 100);
    switch (device.protocol) {
      case DeviceProtocol.hue:
        if (capability == 'dim') {
          await _hueGroupAction(device.ip, _hueUsername(device), {'bri': (clamped * 254 / 100).round()});
          return;
        }
        if (capability == 'color' && value >= 0) {
          // value here is expected to be a 0-360 hue degree, pre-scaled by
          // the caller into Hue's 0-65535 range isn't assumed - this path
          // is for brightness/color-temp style single-value capabilities.
          await _hueGroupAction(device.ip, _hueUsername(device), {'hue': (clamped * 65535 / 100).round()});
          return;
        }
        break;
      case DeviceProtocol.kasa:
        if (capability == 'dim') {
          await _kasaCommand(device.ip, {
            'smartlife.iot.smartbulb.lightingservice': {
              'transition_light_state': {'on_off': 1, 'brightness': clamped}
            }
          });
          return;
        }
        break;
      case DeviceProtocol.genericHttp:
        await _genericHttpCommand(device, capability, clamped.toString());
        return;
      case DeviceProtocol.cast:
      case DeviceProtocol.samsungTv:
      case DeviceProtocol.lgWebos:
      case DeviceProtocol.upnp:
      case DeviceProtocol.mqtt:
      case DeviceProtocol.unknown:
        break;
    }
    throw UnimplementedProtocolException(
      device.protocol,
      "${device.name} doesn't support '$capability' control.",
    );
  }

  // --- Philips Hue -----------------------------------------------------

  String? _hueUsername(NetworkDevice device) => device.capabilities['hue_username'] as String?;

  /// Presses-the-link-button pairing flow. Call this, ask the user to press
  /// the physical button on the bridge, then retry within ~30s. Returns the
  /// username/token to persist on the device record (capabilities.hue_username).
  Future<String> pairHueBridge(String bridgeIp) async {
    final res = await _client
        .post(Uri.parse('http://$bridgeIp/api'), body: jsonEncode({'devicetype': 'jarvis#phone'}))
        .timeout(const Duration(seconds: 5));
    final decoded = jsonDecode(res.body);
    if (decoded is List && decoded.isNotEmpty) {
      final entry = decoded.first as Map<String, dynamic>;
      if (entry.containsKey('success')) {
        return (entry['success'] as Map<String, dynamic>)['username'] as String;
      }
      if (entry.containsKey('error')) {
        final err = entry['error'] as Map<String, dynamic>;
        throw HueNotPairedException(err['description']?.toString() ?? 'Press the link button on the Hue bridge, then try again.');
      }
    }
    throw HueNotPairedException('Unexpected response from the Hue bridge.');
  }

  /// Controls group 0 - Hue's built-in "all lights" group - rather than
  /// requiring per-light enumeration, since scanning only discovers the
  /// bridge itself, not individual lights.
  Future<void> _hueGroupAction(String bridgeIp, String? username, Map<String, dynamic> body) async {
    if (username == null) {
      throw HueNotPairedException('This Hue bridge needs to be paired first - press its link button, then try again.');
    }
    final res = await _client
        .put(Uri.parse('http://$bridgeIp/api/$username/groups/0/action'), body: jsonEncode(body))
        .timeout(const Duration(seconds: 5));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw DeviceControlException('Hue bridge returned ${res.statusCode}');
    }
  }

  // --- TP-Link Kasa ------------------------------------------------------

  /// Kasa's legacy local-control protocol: a 4-byte big-endian length
  /// prefix followed by a payload XOR-"encrypted" with a rolling key
  /// starting at 171. Undocumented by TP-Link but stable and widely used
  /// by the smart-home community for years.
  Future<Map<String, dynamic>> _kasaCommand(String ip, Map<String, dynamic> command) async {
    final socket = await Socket.connect(ip, 9999, timeout: const Duration(seconds: 5));
    try {
      final payload = _kasaEncrypt(jsonEncode(command));
      final length = ByteData(4)..setUint32(0, payload.length, Endian.big);
      socket.add(length.buffer.asUint8List());
      socket.add(payload);
      await socket.flush();

      final completer = Completer<List<int>>();
      final buffer = <int>[];
      final sub = socket.listen(
        buffer.addAll,
        onDone: () => completer.complete(buffer),
        onError: completer.completeError,
      );
      final response = await completer.future.timeout(const Duration(seconds: 5));
      await sub.cancel();
      if (response.length <= 4) return {};
      final decrypted = _kasaDecrypt(response.sublist(4));
      return jsonDecode(decrypted) as Map<String, dynamic>;
    } finally {
      socket.destroy();
    }
  }

  List<int> _kasaEncrypt(String plaintext) {
    var key = 171;
    final result = <int>[];
    for (final byte in utf8.encode(plaintext)) {
      final encrypted = key ^ byte;
      key = encrypted;
      result.add(encrypted);
    }
    return result;
  }

  String _kasaDecrypt(List<int> ciphertext) {
    var key = 171;
    final result = <int>[];
    for (final byte in ciphertext) {
      result.add(key ^ byte);
      key = byte;
    }
    return utf8.decode(result);
  }

  // --- Generic HTTP REST ---------------------------------------------

  /// Best-effort convention (`POST apiEndpoint {"command": ..., "value": ...}`)
  /// for devices whose actual API was learned separately (e.g. by the n8n
  /// identify workflow's manufacturer research) and stored in
  /// `device.apiEndpoint`. There's no way to guarantee this matches an
  /// arbitrary manufacturer's real API shape without that prior research.
  Future<void> _genericHttpCommand(NetworkDevice device, String command, String value) async {
    final endpoint = device.apiEndpoint ?? 'http://${device.ip}/';
    final res = await _client
        .post(Uri.parse(endpoint), body: jsonEncode({'command': command, 'value': value}))
        .timeout(const Duration(seconds: 5));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw DeviceControlException('${device.name} returned ${res.statusCode}');
    }
  }

  void dispose() => _client.close();
}

class DeviceControlException implements Exception {
  final String message;
  DeviceControlException(this.message);
  @override
  String toString() => message;
}

class HueNotPairedException implements Exception {
  final String message;
  HueNotPairedException(this.message);
  @override
  String toString() => message;
}
