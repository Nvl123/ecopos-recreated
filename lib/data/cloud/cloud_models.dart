/// Models for the cloud store account, device pairing, and session.
class CloudStore {
  const CloudStore({
    required this.id,
    required this.name,
    required this.email,
    required this.createdAt,
  });

  factory CloudStore.fromJson(Map<String, dynamic> json) {
    return CloudStore(
      id: _asString(json['id']),
      name: _asString(json['name']),
      email: _asString(json['email']),
      createdAt: _asInt(json['createdAt']),
    );
  }

  final String id;
  final String name;
  final String email;
  final int createdAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'email': email,
    'createdAt': createdAt,
  };
}

class CloudDevice {
  const CloudDevice({
    required this.id,
    required this.storeId,
    required this.name,
    required this.platform,
    required this.createdAt,
    this.lastSyncAt,
    this.revokedAt,
    this.isCurrent = false,
  });

  factory CloudDevice.fromJson(Map<String, dynamic> json) {
    return CloudDevice(
      id: _asString(json['id']),
      storeId: _asString(json['storeId']),
      name: _asString(json['name']),
      platform: _asString(json['platform'], fallback: 'android'),
      createdAt: _asInt(json['createdAt']),
      lastSyncAt: _asNullableInt(json['lastSyncAt']),
      revokedAt: _asNullableInt(json['revokedAt']),
      isCurrent: json['isCurrent'] == true,
    );
  }

  final String id;
  final String storeId;
  final String name;
  final String platform;
  final int createdAt;
  final int? lastSyncAt;
  final int? revokedAt;
  final bool isCurrent;

  bool get isActive => revokedAt == null;

  CloudDevice copyWith({
    String? name,
    String? platform,
    int? lastSyncAt,
    int? revokedAt,
    bool? isCurrent,
  }) {
    return CloudDevice(
      id: id,
      storeId: storeId,
      name: name ?? this.name,
      platform: platform ?? this.platform,
      createdAt: createdAt,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      revokedAt: revokedAt ?? this.revokedAt,
      isCurrent: isCurrent ?? this.isCurrent,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'storeId': storeId,
    'name': name,
    'platform': platform,
    'createdAt': createdAt,
    'lastSyncAt': lastSyncAt,
    'revokedAt': revokedAt,
    'isCurrent': isCurrent,
  };
}

class CloudSession {
  const CloudSession({
    required this.token,
    required this.store,
    required this.device,
  });

  factory CloudSession.fromJson(Map<String, dynamic> json) {
    return CloudSession(
      token: _asString(json['token']),
      store: CloudStore.fromJson(
        Map<String, dynamic>.from(json['store'] as Map),
      ),
      device: CloudDevice.fromJson(
        Map<String, dynamic>.from(json['device'] as Map),
      ),
    );
  }

  final String token;
  final CloudStore store;
  final CloudDevice device;

  CloudSession copyWith({CloudStore? store, CloudDevice? device}) {
    return CloudSession(
      token: token,
      store: store ?? this.store,
      device: device ?? this.device,
    );
  }

  Map<String, dynamic> toJson() => {
    'token': token,
    'store': store.toJson(),
    'device': device.toJson(),
  };
}

class PairingCodeInfo {
  const PairingCodeInfo({
    required this.code,
    required this.expiresAt,
    required this.expiresInMinutes,
  });

  factory PairingCodeInfo.fromJson(Map<String, dynamic> json) {
    return PairingCodeInfo(
      code: _asString(json['code']),
      expiresAt: _asInt(json['expiresAt']),
      expiresInMinutes: _asInt(json['expiresInMinutes']),
    );
  }

  final String code;
  final int expiresAt;
  final int expiresInMinutes;

  DateTime get expiresAtDate =>
      DateTime.fromMillisecondsSinceEpoch(expiresAt);

  bool get isExpired => DateTime.now().millisecondsSinceEpoch >= expiresAt;
}

class CloudProfile {
  const CloudProfile({required this.store, required this.device});

  final CloudStore store;
  final CloudDevice device;
}

String _asString(Object? value, {String fallback = ''}) {
  return value is String ? value : fallback;
}

int _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}

int? _asNullableInt(Object? value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return int.tryParse(value);
  return null;
}
