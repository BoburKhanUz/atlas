// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'purchase_check_outfit.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$PurchaseCheckOutfit extends PurchaseCheckOutfit {
  @override
  final int score;
  @override
  final BuiltList<PurchaseCheckOutfitPiece> pieces;

  factory _$PurchaseCheckOutfit([void Function(PurchaseCheckOutfitBuilder)? updates]) =>
      (PurchaseCheckOutfitBuilder()..update(updates))._build();

  _$PurchaseCheckOutfit._({required this.score, required this.pieces}) : super._();
  @override
  PurchaseCheckOutfit rebuild(void Function(PurchaseCheckOutfitBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  PurchaseCheckOutfitBuilder toBuilder() => PurchaseCheckOutfitBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PurchaseCheckOutfit && score == other.score && pieces == other.pieces;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, score.hashCode);
    _$hash = $jc(_$hash, pieces.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PurchaseCheckOutfit')
          ..add('score', score)
          ..add('pieces', pieces))
        .toString();
  }
}

class PurchaseCheckOutfitBuilder implements Builder<PurchaseCheckOutfit, PurchaseCheckOutfitBuilder> {
  _$PurchaseCheckOutfit? _$v;

  int? _score;
  int? get score => _$this._score;
  set score(int? score) => _$this._score = score;

  ListBuilder<PurchaseCheckOutfitPiece>? _pieces;
  ListBuilder<PurchaseCheckOutfitPiece> get pieces => _$this._pieces ??= ListBuilder<PurchaseCheckOutfitPiece>();
  set pieces(ListBuilder<PurchaseCheckOutfitPiece>? pieces) => _$this._pieces = pieces;

  PurchaseCheckOutfitBuilder() {
    PurchaseCheckOutfit._defaults(this);
  }

  PurchaseCheckOutfitBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _score = $v.score;
      _pieces = $v.pieces.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PurchaseCheckOutfit other) {
    _$v = other as _$PurchaseCheckOutfit;
  }

  @override
  void update(void Function(PurchaseCheckOutfitBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PurchaseCheckOutfit build() => _build();

  _$PurchaseCheckOutfit _build() {
    _$PurchaseCheckOutfit _$result;
    try {
      _$result =
          _$v ??
          _$PurchaseCheckOutfit._(
            score: BuiltValueNullFieldError.checkNotNull(score, r'PurchaseCheckOutfit', 'score'),
            pieces: pieces.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'pieces';
        pieces.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'PurchaseCheckOutfit', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
