import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:network_info_plus/network_info_plus.dart';

import '../models/network_device.dart';

/// Scans the phone's current WiFi /24 subnet for live hosts and
/// fingerprints each one against a fixed set of smart-home protocol ports.
///
/// Two honest limitations, both platform restrictions rather than bugs:
/// - MAC address discovery is best-effort. Android 10+ blocks apps from
///   reading the full ARP table for privacy reasons; `/proc/net/arp` only
///   works on some OEM builds/Android versions. Devices where it fails are
///   still returned - just with `mac: null` - and identification falls back
///   to protocol fingerprint + open ports.
/// - There is no reverse-DNS lookup here (Dart has no built-in PTR query),
///   so `name` is the bare IP unless a later step (Supabase/manual rename)
///   fills in something friendlier.
class NetworkScannerService {
  static const List<int> _candidatePorts = [80, 443, 9999, 8008, 8001, 8002, 3000, 1883];
  static const Duration _connectTimeout = Duration(milliseconds: 400);
  static const int _batchSize = 24;

  final NetworkInfo _netInfo;
  final http.Client _client;

  NetworkScannerService({NetworkInfo? netInfo, http.Client? client})
      : _netInfo = netInfo ?? NetworkInfo(),
        _client = client ?? http.Client();

  /// Sweeps the local /24, probing every host for the protocol ports listed
  /// above plus a UPnP/SSDP broadcast. Reports progress via [onProgress] as
  /// (hostsScanned, totalHosts) so the UI/voice layer can narrate it.
  Future<List<NetworkDevice>> scan({void Function(int scanned, int total)? onProgress}) async {
    final localIp = await _localIp();
    if (localIp == null) {
      throw NetworkScanException('Could not determine your WiFi IP - are you connected to WiFi?');
    }
    final prefix = _subnetPrefix(localIp);
    if (prefix == null) {
      throw NetworkScanException('Unexpected IP format: $localIp');
    }

    final upnpHosts = await _ssdpDiscover();

    final octets = List<int>.generate(254, (i) => i + 1);
    final liveHosts = <String, Set<int>>{};
    var scanned = 0;

    for (var i = 0; i < octets.length; i += _batchSize) {
      final batch = octets.sublist(i, (i + _batchSize).clamp(0, octets.length));
      await Future.wait(batch.map((octet) async {
        final ip = '$prefix.$octet';
        if (ip != localIp) {
          final result = await _probeHost(ip);
          if (result.alive || upnpHosts.contains(ip)) {
            liveHosts[ip] = result.openPorts;
          }
        }
        scanned++;
        onProgress?.call(scanned, octets.length);
      }));
    }

    final devices = <NetworkDevice>[];
    for (final entry in liveHosts.entries) {
      final ip = entry.key;
      final openPorts = entry.value;
      final protocol = await _detectProtocol(ip, openPorts, isUpnp: upnpHosts.contains(ip));
      final mac = await _lookupMac(ip);
      devices.add(NetworkDevice(
        name: ip,
        ip: ip,
        mac: mac,
        protocol: protocol,
        capabilities: _defaultCapabilities(protocol),
        lastSeen: DateTime.now(),
      ));
    }
    return devices;
  }

  Map<String, dynamic> _defaultCapabilities(DeviceProtocol protocol) {
    switch (protocol) {
      case DeviceProtocol.hue:
        return {'on_off': true, 'dim': true, 'color': true};
      case DeviceProtocol.kasa:
        return {'on_off': true, 'dim': true};
      case DeviceProtocol.cast:
      case DeviceProtocol.samsungTv:
      case DeviceProtocol.lgWebos:
        return {'on_off': true, 'volume': true};
      case DeviceProtocol.genericHttp:
        return {'on_off': true};
      case DeviceProtocol.upnp:
      case DeviceProtocol.mqtt:
      case DeviceProtocol.unknown:
        return {};
    }
  }

  Future<String?> _localIp() async {
    try {
      final wifiIp = await _netInfo.getWifiIP();
      if (wifiIp != null && wifiIp.isNotEmpty) return wifiIp;
    } catch (_) {
      // Falls through to the NetworkInterface scan below - covers Windows,
      // where network_info_plus's WiFi-specific query doesn't apply.
    }
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (!addr.isLoopback && !addr.address.startsWith('169.254.')) {
            return addr.address;
          }
        }
      }
    } catch (_) {}
    return null;
  }

  String? _subnetPrefix(String ip) {
    final parts = ip.split('.');
    if (parts.length != 4) return null;
    return '${parts[0]}.${parts[1]}.${parts[2]}';
  }

  Future<_ProbeResult> _probeHost(String ip) async {
    final open = <int>{};
    var alive = false;
    await Future.wait(_candidatePorts.map((port) async {
      try {
        final socket = await Socket.connect(ip, port, timeout: _connectTimeout);
        open.add(port);
        alive = true;
        socket.destroy();
      } on SocketException catch (e) {
        // A refusal (vs. a timeout) still proves a device answered at this
        // address - the port's just closed. Timeouts usually mean nothing
        // is at that address at all, so they're treated as "not alive".
        final refused = e.osError?.errorCode == 111 || e.message.toLowerCase().contains('refused');
        if (refused) alive = true;
      } catch (_) {}
    }));
    return _ProbeResult(alive: alive, openPorts: open);
  }

  Future<DeviceProtocol> _detectProtocol(String ip, Set<int> openPorts, {required bool isUpnp}) async {
    if (openPorts.contains(9999)) return DeviceProtocol.kasa;
    if (openPorts.contains(8008)) return DeviceProtocol.cast;
    if (openPorts.contains(8001) || openPorts.contains(8002)) return DeviceProtocol.samsungTv;
    if (openPorts.contains(3000)) return DeviceProtocol.lgWebos;
    if (openPorts.contains(1883)) return DeviceProtocol.mqtt;
    if (openPorts.contains(80) && await _looksLikeHueBridge(ip)) return DeviceProtocol.hue;
    if (openPorts.contains(80) || openPorts.contains(443)) return DeviceProtocol.genericHttp;
    if (isUpnp) return DeviceProtocol.upnp;
    return DeviceProtocol.unknown;
  }

  /// Hue bridges serve /description.xml on port 80 with a distinctive
  /// "Philips hue" marker in the body - the cheapest reliable way to tell a
  /// bridge apart from any other device that happens to have port 80 open.
  Future<bool> _looksLikeHueBridge(String ip) async {
    try {
      final res = await _client.get(Uri.parse('http://$ip/description.xml')).timeout(const Duration(seconds: 2));
      return res.body.toLowerCase().contains('philips hue');
    } catch (_) {
      return false;
    }
  }

  /// Best-effort MAC lookup - see the class doc comment for why this isn't
  /// guaranteed to succeed on modern Android.
  Future<String?> _lookupMac(String ip) async {
    try {
      if (Platform.isAndroid || Platform.isLinux) {
        final arpFile = File('/proc/net/arp');
        if (await arpFile.exists()) {
          final lines = await arpFile.readAsLines();
          for (final line in lines.skip(1)) {
            final cols = line.trim().split(RegExp(r'\s+'));
            if (cols.isNotEmpty && cols[0] == ip && cols.length >= 4) {
              final mac = cols[3];
              if (mac != '00:00:00:00:00:00') return mac;
            }
          }
        }
        return null;
      }
      if (Platform.isWindows) {
        final result = await Process.run('arp', ['-a', ip]);
        final out = result.stdout.toString();
        final match = RegExp(r'([0-9a-fA-F]{2}-){5}[0-9a-fA-F]{2}').firstMatch(out);
        return match?.group(0)?.replaceAll('-', ':');
      }
    } catch (_) {}
    return null;
  }

  /// One SSDP M-SEARCH broadcast, collecting whichever device IPs reply
  /// within [timeout]. Best-effort - some networks/OSes block multicast.
  Future<Set<String>> _ssdpDiscover({Duration timeout = const Duration(seconds: 2)}) async {
    final found = <String>{};
    RawDatagramSocket? socket;
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = true;
      const query = 'M-SEARCH * HTTP/1.1\r\n'
          'HOST: 239.255.255.250:1900\r\n'
          'MAN: "ssdp:discover"\r\n'
          'MX: 2\r\n'
          'ST: ssdp:all\r\n\r\n';
      socket.send(query.codeUnits, InternetAddress('239.255.255.250'), 1900);
      final sub = socket.listen((event) {
        if (event == RawSocketEvent.read) {
          final datagram = socket!.receive();
          if (datagram != null) found.add(datagram.address.address);
        }
      });
      await Future.delayed(timeout);
      await sub.cancel();
    } catch (_) {
      // Multicast unsupported/blocked - SSDP devices just won't get the
      // 'upnp' protocol tag; port-based detection still covers the rest.
    } finally {
      socket?.close();
    }
    return found;
  }

  void dispose() => _client.close();
}

class _ProbeResult {
  final bool alive;
  final Set<int> openPorts;
  _ProbeResult({required this.alive, required this.openPorts});
}

class NetworkScanException implements Exception {
  final String message;
  NetworkScanException(this.message);
  @override
  String toString() => message;
}
