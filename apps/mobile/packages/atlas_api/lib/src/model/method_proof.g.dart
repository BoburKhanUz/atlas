// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'method_proof.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$MethodProof extends MethodProof {
  @override
  final bool required_;
  @override
  final String? phone;
  @override
  final String? email;
  @override
  final bool telegram;

  factory _$MethodProof([void Function(MethodProofBuilder)? updates]) =>
      (MethodProofBuilder()..update(updates))._build();

  _$MethodProof._({required this.required_, this.phone, this.email, required this.telegram}) : super._();
  @override
  MethodProof rebuild(void Function(MethodProofBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  MethodProofBuilder toBuilder() => MethodProofBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is MethodProof &&
        required_ == other.required_ &&
        phone == other.phone &&
        email == other.email &&
        telegram == other.telegram;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, required_.hashCode);
    _$hash = $jc(_$hash, phone.hashCode);
    _$hash = $jc(_$hash, email.hashCode);
    _$hash = $jc(_$hash, telegram.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'MethodProof')
          ..add('required_', required_)
          ..add('phone', phone)
          ..add('email', email)
          ..add('telegram', telegram))
        .toString();
  }
}

class MethodProofBuilder implements Builder<MethodProof, MethodProofBuilder> {
  _$MethodProof? _$v;

  bool? _required_;
  bool? get required_ => _$this._required_;
  set required_(bool? required_) => _$this._required_ = required_;

  String? _phone;
  String? get phone => _$this._phone;
  set phone(String? phone) => _$this._phone = phone;

  String? _email;
  String? get email => _$this._email;
  set email(String? email) => _$this._email = email;

  bool? _telegram;
  bool? get telegram => _$this._telegram;
  set telegram(bool? telegram) => _$this._telegram = telegram;

  MethodProofBuilder() {
    MethodProof._defaults(this);
  }

  MethodProofBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _required_ = $v.required_;
      _phone = $v.phone;
      _email = $v.email;
      _telegram = $v.telegram;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(MethodProof other) {
    _$v = other as _$MethodProof;
  }

  @override
  void update(void Function(MethodProofBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  MethodProof build() => _build();

  _$MethodProof _build() {
    final _$result =
        _$v ??
        _$MethodProof._(
          required_: BuiltValueNullFieldError.checkNotNull(required_, r'MethodProof', 'required_'),
          phone: phone,
          email: email,
          telegram: BuiltValueNullFieldError.checkNotNull(telegram, r'MethodProof', 'telegram'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
