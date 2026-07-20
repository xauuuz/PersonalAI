/// Protocols NetworkScannerService knows how to fingerprint. `unknown` means
/// a device was discovered but none of the known protocol probes matched.
enum DeviceProtocol { hue, kasa, cast, samsungTv, lgWebos, upnp, mqtt, genericHttp, unknown }

DeviceProtocol deviceProtocolFromString(String value) {
  switch (value) {
    case 'hue':
      return DeviceProtocol.hue;
    case 'kasa':
      return DeviceProtocol.kasa;
    case 'cast':
      return DeviceProtocol.cast;
    case 'samsung_tv':
      return DeviceProtocol.samsungTv;
    case 'lg_webos':
      return DeviceProtocol.lgWebos;
    case 'upnp':
      return DeviceProtocol.upnp;
    case 'mqtt':
      return DeviceProtocol.mqtt;
    case 'generic_http':
      return DeviceProtocol.genericHttp;
    default:
      return DeviceProtocol.unknown;
  }
}

String deviceProtocolToString(DeviceProtocol protocol) {
  switch (protocol) {
    case DeviceProtocol.hue:
      return 'hue';
    case DeviceProtocol.kasa:
      return 'kasa';
    case DeviceProtocol.cast:
      return 'cast';
    case DeviceProtocol.samsungTv:
      return 'samsung_tv';
    case DeviceProtocol.lgWebos:
      return 'lg_webos';
    case DeviceProtocol.upnp:
      return 'upnp';
    case DeviceProtocol.mqtt:
      return 'mqtt';
    case DeviceProtocol.genericHttp:
      return 'generic_http';
    case DeviceProtocol.unknown:
      return 'unknown';
  }
}

/// A device on the local network, as tracked in Supabase's `devices` table.
/// Discovery (scan + identify) happens through NetworkScannerService and the
/// n8n `/jarvis-network/identify` webhook; control commands are sent
/// directly from this device to `ip` over the LAN (see DeviceControlService)
/// since n8n's remote host can't reach local subnet addresses.
class NetworkDevice {
  final String? id;
  final String name;
  final String ip;
  final String? mac;
  final String? manufacturer;
  final DeviceProtocol protocol;
  final String? apiEndpoint;
  final Map<String, dynamic> capabilities;
  final DateTime? lastSeen;

  NetworkDevice({
    this.id,
    required this.name,
    required this.ip,
    this.mac,
    this.manufacturer,
    this.protocol = DeviceProtocol.unknown,
    this.apiEndpoint,
    this.capabilities = const {},
    this.lastSeen,
  });

  bool get isControllable =>
      protocol == DeviceProtocol.hue || protocol == DeviceProtocol.kasa || protocol == DeviceProtocol.genericHttp;

  bool hasCapability(String capability) => capabilities.containsKey(capability);

  NetworkDevice copyWith({
    String? id,
    String? name,
    String? ip,
    String? mac,
    String? manufacturer,
    DeviceProtocol? protocol,
    String? apiEndpoint,
    Map<String, dynamic>? capabilities,
    DateTime? lastSeen,
  }) =>
      NetworkDevice(
        id: id ?? this.id,
        name: name ?? this.name,
        ip: ip ?? this.ip,
        mac: mac ?? this.mac,
        manufacturer: manufacturer ?? this.manufacturer,
        protocol: protocol ?? this.protocol,
        apiEndpoint: apiEndpoint ?? this.apiEndpoint,
        capabilities: capabilities ?? this.capabilities,
        lastSeen: lastSeen ?? this.lastSeen,
      );

  factory NetworkDevice.fromJson(Map<String, dynamic> json) => NetworkDevice(
        id: json['id']?.toString(),
        name: (json['name'] ?? json['ip'] ?? 'Unknown device').toString(),
        ip: (json['ip'] ?? '').toString(),
        mac: json['mac']?.toString(),
        manufacturer: json['manufacturer']?.toString(),
        protocol: deviceProtocolFromString((json['protocol'] ?? '').toString()),
        apiEndpoint: json['api_endpoint']?.toString(),
        capabilities: json['capabilities'] is Map
            ? Map<String, dynamic>.from(json['capabilities'] as Map)
            : const {},
        lastSeen: json['last_seen'] != null ? DateTime.tryParse(json['last_seen'].toString()) : null,
      );

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        'name': name,
        'ip': ip,
        if (mac != null) 'mac': mac,
        if (manufacturer != null) 'manufacturer': manufacturer,
        'protocol': deviceProtocolToString(protocol),
        if (apiEndpoint != null) 'api_endpoint': apiEndpoint,
        'capabilities': capabilities,
      };
}

/// Thrown by DeviceControlService when a protocol has no control
/// implementation yet (Cast, Samsung Tizen, LG webOS, UPnP, MQTT) -
/// discovery/tracking works, sending commands doesn't.
class UnimplementedProtocolException implements Exception {
  final DeviceProtocol protocol;
  final String message;
  UnimplementedProtocolException(this.protocol, this.message);
  @override
  String toString() => message;
}
