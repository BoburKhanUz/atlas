//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'method_proof_channel.g.dart';

class MethodProofChannel extends EnumClass {
  /// How the code travels: by SMS to the account's number, or by e-mail to its address.
  @BuiltValueEnumConst(wireName: r'phone')
  static const MethodProofChannel phone = _$phone;

  /// How the code travels: by SMS to the account's number, or by e-mail to its address.
  @BuiltValueEnumConst(wireName: r'email')
  static const MethodProofChannel email = _$email;

  /// How the code travels: by SMS to the account's number, or by e-mail to its address.
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const MethodProofChannel unknownDefaultOpenApi = _$unknownDefaultOpenApi;

  static Serializer<MethodProofChannel> get serializer => _$methodProofChannelSerializer;

  const MethodProofChannel._(String name) : super(name);

  static BuiltSet<MethodProofChannel> get values => _$values;
  static MethodProofChannel valueOf(String name) => _$valueOf(name);
}

/// Optionally, enum_class can generate a mixin to go with your enum for use
/// with Angular. It exposes your enum constants as getters. So, if you mix it
/// in to your Dart component class, the values become available to the
/// corresponding Angular template.
///
/// Trigger mixin generation by writing a line like this one next to your enum.
abstract class MethodProofChannelMixin = Object with _$MethodProofChannelMixin;
