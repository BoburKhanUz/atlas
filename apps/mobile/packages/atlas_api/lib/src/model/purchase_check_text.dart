//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'purchase_check_text.g.dart';

/// The verdict's words, in the request's language.
///
/// Properties:
/// * [state] - none: the fixed text; pending: an AI text is being written (the fixed text meanwhile); done: the AI text.
/// * [source_] - rules: the fixed text; ai: written by the AI (it carries \"Shikoyat qilish\").
/// * [text]
@BuiltValue()
abstract class PurchaseCheckText implements Built<PurchaseCheckText, PurchaseCheckTextBuilder> {
  /// none: the fixed text; pending: an AI text is being written (the fixed text meanwhile); done: the AI text.
  @BuiltValueField(wireName: r'state')
  PurchaseCheckTextStateEnum get state;
  // enum stateEnum {  none,  pending,  done,  };

  /// rules: the fixed text; ai: written by the AI (it carries \"Shikoyat qilish\").
  @BuiltValueField(wireName: r'source')
  PurchaseCheckTextSource_Enum get source_;
  // enum source_Enum {  rules,  ai,  };

  @BuiltValueField(wireName: r'text')
  String get text;

  PurchaseCheckText._();

  factory PurchaseCheckText([void updates(PurchaseCheckTextBuilder b)]) = _$PurchaseCheckText;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PurchaseCheckTextBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PurchaseCheckText> get serializer => _$PurchaseCheckTextSerializer();
}

class _$PurchaseCheckTextSerializer implements PrimitiveSerializer<PurchaseCheckText> {
  @override
  final Iterable<Type> types = const [PurchaseCheckText, _$PurchaseCheckText];

  @override
  final String wireName = r'PurchaseCheckText';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PurchaseCheckText object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'state';
    yield serializers.serialize(object.state, specifiedType: const FullType(PurchaseCheckTextStateEnum));
    yield r'source';
    yield serializers.serialize(object.source_, specifiedType: const FullType(PurchaseCheckTextSource_Enum));
    yield r'text';
    yield serializers.serialize(object.text, specifiedType: const FullType(String));
  }

  @override
  Object serialize(Serializers serializers, PurchaseCheckText object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PurchaseCheckTextBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'state':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(PurchaseCheckTextStateEnum),
          ) as PurchaseCheckTextStateEnum;
          result.state = valueDes;
          break;
        case r'source':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(PurchaseCheckTextSource_Enum),
          ) as PurchaseCheckTextSource_Enum;
          result.source_ = valueDes;
          break;
        case r'text':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.text = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PurchaseCheckText deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PurchaseCheckTextBuilder();
    final serializedList = (serialized as Iterable<Object?>).toList();
    final unhandled = <Object?>[];
    _deserializeProperties(
      serializers,
      serialized,
      specifiedType: specifiedType,
      serializedList: serializedList,
      unhandled: unhandled,
      result: result,
    );
    return result.build();
  }
}

class PurchaseCheckTextStateEnum extends EnumClass {
  /// none: the fixed text; pending: an AI text is being written (the fixed text meanwhile); done: the AI text.
  @BuiltValueEnumConst(wireName: r'none')
  static const PurchaseCheckTextStateEnum none = _$purchaseCheckTextStateEnum_none;

  /// none: the fixed text; pending: an AI text is being written (the fixed text meanwhile); done: the AI text.
  @BuiltValueEnumConst(wireName: r'pending')
  static const PurchaseCheckTextStateEnum pending = _$purchaseCheckTextStateEnum_pending;

  /// none: the fixed text; pending: an AI text is being written (the fixed text meanwhile); done: the AI text.
  @BuiltValueEnumConst(wireName: r'done')
  static const PurchaseCheckTextStateEnum done = _$purchaseCheckTextStateEnum_done;

  /// none: the fixed text; pending: an AI text is being written (the fixed text meanwhile); done: the AI text.
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const PurchaseCheckTextStateEnum unknownDefaultOpenApi = _$purchaseCheckTextStateEnum_unknownDefaultOpenApi;

  static Serializer<PurchaseCheckTextStateEnum> get serializer => _$purchaseCheckTextStateEnumSerializer;

  const PurchaseCheckTextStateEnum._(String name) : super(name);

  static BuiltSet<PurchaseCheckTextStateEnum> get values => _$purchaseCheckTextStateEnumValues;
  static PurchaseCheckTextStateEnum valueOf(String name) => _$purchaseCheckTextStateEnumValueOf(name);
}

class PurchaseCheckTextSource_Enum extends EnumClass {
  /// rules: the fixed text; ai: written by the AI (it carries \"Shikoyat qilish\").
  @BuiltValueEnumConst(wireName: r'rules')
  static const PurchaseCheckTextSource_Enum rules = _$purchaseCheckTextSourceEnum_rules;

  /// rules: the fixed text; ai: written by the AI (it carries \"Shikoyat qilish\").
  @BuiltValueEnumConst(wireName: r'ai')
  static const PurchaseCheckTextSource_Enum ai = _$purchaseCheckTextSourceEnum_ai;

  /// rules: the fixed text; ai: written by the AI (it carries \"Shikoyat qilish\").
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const PurchaseCheckTextSource_Enum unknownDefaultOpenApi = _$purchaseCheckTextSourceEnum_unknownDefaultOpenApi;

  static Serializer<PurchaseCheckTextSource_Enum> get serializer => _$purchaseCheckTextSourceEnumSerializer;

  const PurchaseCheckTextSource_Enum._(String name) : super(name);

  static BuiltSet<PurchaseCheckTextSource_Enum> get values => _$purchaseCheckTextSourceEnumValues;
  static PurchaseCheckTextSource_Enum valueOf(String name) => _$purchaseCheckTextSourceEnumValueOf(name);
}
