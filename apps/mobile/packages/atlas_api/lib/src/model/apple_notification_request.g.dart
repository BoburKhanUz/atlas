// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'apple_notification_request.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$AppleNotificationRequest extends AppleNotificationRequest {
  @override
  final String signedPayload;

  factory _$AppleNotificationRequest([void Function(AppleNotificationRequestBuilder)? updates]) =>
      (AppleNotificationRequestBuilder()..update(updates))._build();

  _$AppleNotificationRequest._({required this.signedPayload}) : super._();
  @override
  AppleNotificationRequest rebuild(void Function(AppleNotificationRequestBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  AppleNotificationRequestBuilder toBuilder() => AppleNotificationRequestBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is AppleNotificationRequest && signedPayload == other.signedPayload;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, signedPayload.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'AppleNotificationRequest')..add('signedPayload', signedPayload)).toString();
  }
}

class AppleNotificationRequestBuilder implements Builder<AppleNotificationRequest, AppleNotificationRequestBuilder> {
  _$AppleNotificationRequest? _$v;

  String? _signedPayload;
  String? get signedPayload => _$this._signedPayload;
  set signedPayload(String? signedPayload) => _$this._signedPayload = signedPayload;

  AppleNotificationRequestBuilder() {
    AppleNotificationRequest._defaults(this);
  }

  AppleNotificationRequestBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _signedPayload = $v.signedPayload;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(AppleNotificationRequest other) {
    _$v = other as _$AppleNotificationRequest;
  }

  @override
  void update(void Function(AppleNotificationRequestBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  AppleNotificationRequest build() => _build();

  _$AppleNotificationRequest _build() {
    final _$result =
        _$v ??
        _$AppleNotificationRequest._(
          signedPayload: BuiltValueNullFieldError.checkNotNull(
            signedPayload,
            r'AppleNotificationRequest',
            'signedPayload',
          ),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
