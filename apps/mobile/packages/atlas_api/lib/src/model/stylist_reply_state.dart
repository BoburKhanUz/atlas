//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'stylist_reply_state.g.dart';

class StylistReplyState extends EnumClass {
  /// The state of the answer to a user's message: answering (the stylist is preparing it; poll the conversation), answered (the answer follows the message), failed (the stylist could not answer after the worker's attempts; the day's unit was given back, except past the third answer a day that the AI gave and the server refused; POST /api/v1/stylist/messages/{id}/retry answers it again while it is the conversation's last message)
  @BuiltValueEnumConst(wireName: r'answering')
  static const StylistReplyState answering = _$answering;

  /// The state of the answer to a user's message: answering (the stylist is preparing it; poll the conversation), answered (the answer follows the message), failed (the stylist could not answer after the worker's attempts; the day's unit was given back, except past the third answer a day that the AI gave and the server refused; POST /api/v1/stylist/messages/{id}/retry answers it again while it is the conversation's last message)
  @BuiltValueEnumConst(wireName: r'answered')
  static const StylistReplyState answered = _$answered;

  /// The state of the answer to a user's message: answering (the stylist is preparing it; poll the conversation), answered (the answer follows the message), failed (the stylist could not answer after the worker's attempts; the day's unit was given back, except past the third answer a day that the AI gave and the server refused; POST /api/v1/stylist/messages/{id}/retry answers it again while it is the conversation's last message)
  @BuiltValueEnumConst(wireName: r'failed')
  static const StylistReplyState failed = _$failed;

  /// The state of the answer to a user's message: answering (the stylist is preparing it; poll the conversation), answered (the answer follows the message), failed (the stylist could not answer after the worker's attempts; the day's unit was given back, except past the third answer a day that the AI gave and the server refused; POST /api/v1/stylist/messages/{id}/retry answers it again while it is the conversation's last message)
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const StylistReplyState unknownDefaultOpenApi = _$unknownDefaultOpenApi;

  static Serializer<StylistReplyState> get serializer => _$stylistReplyStateSerializer;

  const StylistReplyState._(String name) : super(name);

  static BuiltSet<StylistReplyState> get values => _$values;
  static StylistReplyState valueOf(String name) => _$valueOf(name);
}

/// Optionally, enum_class can generate a mixin to go with your enum for use
/// with Angular. It exposes your enum constants as getters. So, if you mix it
/// in to your Dart component class, the values become available to the
/// corresponding Angular template.
///
/// Trigger mixin generation by writing a line like this one next to your enum.
abstract class StylistReplyStateMixin = Object with _$StylistReplyStateMixin;
