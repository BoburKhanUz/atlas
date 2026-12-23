// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'pub_sub_push_request.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$PubSubPushRequest extends PubSubPushRequest {
  @override
  final PubSubPushRequestMessage message;
  @override
  final String? subscription;

  factory _$PubSubPushRequest([void Function(PubSubPushRequestBuilder)? updates]) =>
      (PubSubPushRequestBuilder()..update(updates))._build();

  _$PubSubPushRequest._({required this.message, this.subscription}) : super._();
  @override
  PubSubPushRequest rebuild(void Function(PubSubPushRequestBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  PubSubPushRequestBuilder toBuilder() => PubSubPushRequestBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PubSubPushRequest && message == other.message && subscription == other.subscription;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, message.hashCode);
    _$hash = $jc(_$hash, subscription.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PubSubPushRequest')
          ..add('message', message)
          ..add('subscription', subscription))
        .toString();
  }
}

class PubSubPushRequestBuilder implements Builder<PubSubPushRequest, PubSubPushRequestBuilder> {
  _$PubSubPushRequest? _$v;

  PubSubPushRequestMessageBuilder? _message;
  PubSubPushRequestMessageBuilder get message => _$this._message ??= PubSubPushRequestMessageBuilder();
  set message(PubSubPushRequestMessageBuilder? message) => _$this._message = message;

  String? _subscription;
  String? get subscription => _$this._subscription;
  set subscription(String? subscription) => _$this._subscription = subscription;

  PubSubPushRequestBuilder() {
    PubSubPushRequest._defaults(this);
  }

  PubSubPushRequestBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _message = $v.message.toBuilder();
      _subscription = $v.subscription;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PubSubPushRequest other) {
    _$v = other as _$PubSubPushRequest;
  }

  @override
  void update(void Function(PubSubPushRequestBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PubSubPushRequest build() => _build();

  _$PubSubPushRequest _build() {
    _$PubSubPushRequest _$result;
    try {
      _$result = _$v ?? _$PubSubPushRequest._(message: message.build(), subscription: subscription);
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'message';
        message.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'PubSubPushRequest', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
