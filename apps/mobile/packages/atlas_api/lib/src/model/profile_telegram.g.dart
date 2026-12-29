// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'profile_telegram.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$ProfileTelegram extends ProfileTelegram {
  @override
  final bool linked;
  @override
  final DateTime? linkedAt;
  @override
  final bool blocked;
  @override
  final String? botUrl;
  @override
  final bool canUnlink;
  @override
  final TelegramNoticeKinds offered;
  @override
  final TelegramNotifications? notifications;

  factory _$ProfileTelegram([void Function(ProfileTelegramBuilder)? updates]) =>
      (ProfileTelegramBuilder()..update(updates))._build();

  _$ProfileTelegram._({
    required this.linked,
    this.linkedAt,
    required this.blocked,
    this.botUrl,
    required this.canUnlink,
    required this.offered,
    this.notifications,
  }) : super._();
  @override
  ProfileTelegram rebuild(void Function(ProfileTelegramBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  ProfileTelegramBuilder toBuilder() => ProfileTelegramBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is ProfileTelegram &&
        linked == other.linked &&
        linkedAt == other.linkedAt &&
        blocked == other.blocked &&
        botUrl == other.botUrl &&
        canUnlink == other.canUnlink &&
        offered == other.offered &&
        notifications == other.notifications;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, linked.hashCode);
    _$hash = $jc(_$hash, linkedAt.hashCode);
    _$hash = $jc(_$hash, blocked.hashCode);
    _$hash = $jc(_$hash, botUrl.hashCode);
    _$hash = $jc(_$hash, canUnlink.hashCode);
    _$hash = $jc(_$hash, offered.hashCode);
    _$hash = $jc(_$hash, notifications.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'ProfileTelegram')
          ..add('linked', linked)
          ..add('linkedAt', linkedAt)
          ..add('blocked', blocked)
          ..add('botUrl', botUrl)
          ..add('canUnlink', canUnlink)
          ..add('offered', offered)
          ..add('notifications', notifications))
        .toString();
  }
}

class ProfileTelegramBuilder implements Builder<ProfileTelegram, ProfileTelegramBuilder> {
  _$ProfileTelegram? _$v;

  bool? _linked;
  bool? get linked => _$this._linked;
  set linked(bool? linked) => _$this._linked = linked;

  DateTime? _linkedAt;
  DateTime? get linkedAt => _$this._linkedAt;
  set linkedAt(DateTime? linkedAt) => _$this._linkedAt = linkedAt;

  bool? _blocked;
  bool? get blocked => _$this._blocked;
  set blocked(bool? blocked) => _$this._blocked = blocked;

  String? _botUrl;
  String? get botUrl => _$this._botUrl;
  set botUrl(String? botUrl) => _$this._botUrl = botUrl;

  bool? _canUnlink;
  bool? get canUnlink => _$this._canUnlink;
  set canUnlink(bool? canUnlink) => _$this._canUnlink = canUnlink;

  TelegramNoticeKindsBuilder? _offered;
  TelegramNoticeKindsBuilder get offered => _$this._offered ??= TelegramNoticeKindsBuilder();
  set offered(TelegramNoticeKindsBuilder? offered) => _$this._offered = offered;

  TelegramNotificationsBuilder? _notifications;
  TelegramNotificationsBuilder get notifications => _$this._notifications ??= TelegramNotificationsBuilder();
  set notifications(TelegramNotificationsBuilder? notifications) => _$this._notifications = notifications;

  ProfileTelegramBuilder() {
    ProfileTelegram._defaults(this);
  }

  ProfileTelegramBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _linked = $v.linked;
      _linkedAt = $v.linkedAt;
      _blocked = $v.blocked;
      _botUrl = $v.botUrl;
      _canUnlink = $v.canUnlink;
      _offered = $v.offered.toBuilder();
      _notifications = $v.notifications?.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(ProfileTelegram other) {
    _$v = other as _$ProfileTelegram;
  }

  @override
  void update(void Function(ProfileTelegramBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  ProfileTelegram build() => _build();

  _$ProfileTelegram _build() {
    _$ProfileTelegram _$result;
    try {
      _$result =
          _$v ??
          _$ProfileTelegram._(
            linked: BuiltValueNullFieldError.checkNotNull(linked, r'ProfileTelegram', 'linked'),
            linkedAt: linkedAt,
            blocked: BuiltValueNullFieldError.checkNotNull(blocked, r'ProfileTelegram', 'blocked'),
            botUrl: botUrl,
            canUnlink: BuiltValueNullFieldError.checkNotNull(canUnlink, r'ProfileTelegram', 'canUnlink'),
            offered: offered.build(),
            notifications: _notifications?.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'offered';
        offered.build();
        _$failedField = 'notifications';
        _notifications?.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'ProfileTelegram', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
