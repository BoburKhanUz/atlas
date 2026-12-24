// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'subscription_limits.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$SubscriptionLimits extends SubscriptionLimits {
  @override
  final int stylistChat;
  @override
  final int outfitExplanation;
  @override
  final int clothingAnalysis;
  @override
  final int colorAnalysis;
  @override
  final int purchaseCheck;
  @override
  final int? wardrobeItems;

  factory _$SubscriptionLimits([void Function(SubscriptionLimitsBuilder)? updates]) =>
      (SubscriptionLimitsBuilder()..update(updates))._build();

  _$SubscriptionLimits._({
    required this.stylistChat,
    required this.outfitExplanation,
    required this.clothingAnalysis,
    required this.colorAnalysis,
    required this.purchaseCheck,
    this.wardrobeItems,
  }) : super._();
  @override
  SubscriptionLimits rebuild(void Function(SubscriptionLimitsBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  SubscriptionLimitsBuilder toBuilder() => SubscriptionLimitsBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is SubscriptionLimits &&
        stylistChat == other.stylistChat &&
        outfitExplanation == other.outfitExplanation &&
        clothingAnalysis == other.clothingAnalysis &&
        colorAnalysis == other.colorAnalysis &&
        purchaseCheck == other.purchaseCheck &&
        wardrobeItems == other.wardrobeItems;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, stylistChat.hashCode);
    _$hash = $jc(_$hash, outfitExplanation.hashCode);
    _$hash = $jc(_$hash, clothingAnalysis.hashCode);
    _$hash = $jc(_$hash, colorAnalysis.hashCode);
    _$hash = $jc(_$hash, purchaseCheck.hashCode);
    _$hash = $jc(_$hash, wardrobeItems.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'SubscriptionLimits')
          ..add('stylistChat', stylistChat)
          ..add('outfitExplanation', outfitExplanation)
          ..add('clothingAnalysis', clothingAnalysis)
          ..add('colorAnalysis', colorAnalysis)
          ..add('purchaseCheck', purchaseCheck)
          ..add('wardrobeItems', wardrobeItems))
        .toString();
  }
}

class SubscriptionLimitsBuilder implements Builder<SubscriptionLimits, SubscriptionLimitsBuilder> {
  _$SubscriptionLimits? _$v;

  int? _stylistChat;
  int? get stylistChat => _$this._stylistChat;
  set stylistChat(int? stylistChat) => _$this._stylistChat = stylistChat;

  int? _outfitExplanation;
  int? get outfitExplanation => _$this._outfitExplanation;
  set outfitExplanation(int? outfitExplanation) => _$this._outfitExplanation = outfitExplanation;

  int? _clothingAnalysis;
  int? get clothingAnalysis => _$this._clothingAnalysis;
  set clothingAnalysis(int? clothingAnalysis) => _$this._clothingAnalysis = clothingAnalysis;

  int? _colorAnalysis;
  int? get colorAnalysis => _$this._colorAnalysis;
  set colorAnalysis(int? colorAnalysis) => _$this._colorAnalysis = colorAnalysis;

  int? _purchaseCheck;
  int? get purchaseCheck => _$this._purchaseCheck;
  set purchaseCheck(int? purchaseCheck) => _$this._purchaseCheck = purchaseCheck;

  int? _wardrobeItems;
  int? get wardrobeItems => _$this._wardrobeItems;
  set wardrobeItems(int? wardrobeItems) => _$this._wardrobeItems = wardrobeItems;

  SubscriptionLimitsBuilder() {
    SubscriptionLimits._defaults(this);
  }

  SubscriptionLimitsBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _stylistChat = $v.stylistChat;
      _outfitExplanation = $v.outfitExplanation;
      _clothingAnalysis = $v.clothingAnalysis;
      _colorAnalysis = $v.colorAnalysis;
      _purchaseCheck = $v.purchaseCheck;
      _wardrobeItems = $v.wardrobeItems;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(SubscriptionLimits other) {
    _$v = other as _$SubscriptionLimits;
  }

  @override
  void update(void Function(SubscriptionLimitsBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  SubscriptionLimits build() => _build();

  _$SubscriptionLimits _build() {
    final _$result =
        _$v ??
        _$SubscriptionLimits._(
          stylistChat: BuiltValueNullFieldError.checkNotNull(stylistChat, r'SubscriptionLimits', 'stylistChat'),
          outfitExplanation: BuiltValueNullFieldError.checkNotNull(
            outfitExplanation,
            r'SubscriptionLimits',
            'outfitExplanation',
          ),
          clothingAnalysis: BuiltValueNullFieldError.checkNotNull(
            clothingAnalysis,
            r'SubscriptionLimits',
            'clothingAnalysis',
          ),
          colorAnalysis: BuiltValueNullFieldError.checkNotNull(colorAnalysis, r'SubscriptionLimits', 'colorAnalysis'),
          purchaseCheck: BuiltValueNullFieldError.checkNotNull(purchaseCheck, r'SubscriptionLimits', 'purchaseCheck'),
          wardrobeItems: wardrobeItems,
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
