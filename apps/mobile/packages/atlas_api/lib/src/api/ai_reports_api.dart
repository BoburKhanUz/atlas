//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

import 'dart:async';

import 'package:built_value/json_object.dart';
import 'package:built_value/serializer.dart';
import 'package:dio/dio.dart';

import 'package:atlas_api/src/model/ai_report_request.dart';
import 'package:atlas_api/src/model/ai_report_response.dart';
import 'package:atlas_api/src/model/error_response.dart';

class AiReportsApi {
  final Dio _dio;

  final Serializers _serializers;

  const AiReportsApi(this._dio, this._serializers);

  /// Report an AI answer, outfit explanation or colour profile result
  /// Reports an AI text the caller was shown (Shikoyat qilish, docs/plan/R4.md); the server copies what was reported in the same transaction, so the report outlives the object. Reportable: one of the caller&#39;s stylist answers (not their own messages); the caller&#39;s outfit choice when it is done, of the last day and has an explanation; the caller&#39;s saved outfit when explanationByStylist is true; the caller&#39;s colour profile when analyzedAt is its current analysis. Anything else (missing, another user&#39;s, not reportable, an older analyzedAt) is 404 NOT_FOUND, the same for each. A report of an AI text the caller already reported answers 200 with that report and changes nothing, whatever its reason and note; a saved outfit&#39;s explanation is the same AI text as the answer or choice it was saved from, both ways. A new report (201) counts against 10 an hour and 20 a Tashkent day per user (429 RATE_LIMITED); repeats and refusals do not count. Needs no AI: accepted while the AI switches are off and beyond the AI quotas.
  ///
  /// Parameters:
  /// * [aiReportRequest]
  /// * [cancelToken] - A [CancelToken] that can be used to cancel the operation
  /// * [headers] - Can be used to add additional headers to the request
  /// * [extras] - Can be used to add flags to the request
  /// * [validateStatus] - A [ValidateStatus] callback that can be used to determine request success based on the HTTP status of the response
  /// * [onSendProgress] - A [ProgressCallback] that can be used to get the send progress
  /// * [onReceiveProgress] - A [ProgressCallback] that can be used to get the receive progress
  ///
  /// Returns a [Future] containing a [Response] with a [AiReportResponse] as data
  /// Throws [DioException] if API call or serialization fails
  Future<Response<AiReportResponse>> reportAiContent({
    required AiReportRequest aiReportRequest,
    CancelToken? cancelToken,
    Map<String, dynamic>? headers,
    Map<String, dynamic>? extra,
    ValidateStatus? validateStatus,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  }) async {
    final _path = r'/api/v1/ai-reports';
    final _options = Options(
      method: r'POST',
      headers: <String, dynamic>{...?headers},
      extra: <String, dynamic>{
        'secure': <Map<String, String>>[
          {'type': 'apiKey', 'name': 'cookieAuth', 'keyName': 'atlas_at', 'where': ''},
          {'type': 'http', 'scheme': 'bearer', 'name': 'bearerAuth'},
        ],
        ...?extra,
      },
      contentType: 'application/json',
      validateStatus: validateStatus,
    );

    dynamic _bodyData;

    try {
      const _type = FullType(AiReportRequest);
      _bodyData = _serializers.serialize(aiReportRequest, specifiedType: _type);
    } catch (error, stackTrace) {
      throw DioException(
        requestOptions: _options.compose(_dio.options, _path),
        type: DioExceptionType.unknown,
        error: error,
        stackTrace: stackTrace,
      );
    }

    final _response = await _dio.request<Object>(
      _path,
      data: _bodyData,
      options: _options,
      cancelToken: cancelToken,
      onSendProgress: onSendProgress,
      onReceiveProgress: onReceiveProgress,
    );

    AiReportResponse? _responseData;

    try {
      final rawResponse = _response.data;
      _responseData = rawResponse == null
          ? null
          : _serializers.deserialize(rawResponse, specifiedType: const FullType(AiReportResponse)) as AiReportResponse;
    } catch (error, stackTrace) {
      throw DioException(
        requestOptions: _response.requestOptions,
        response: _response,
        type: DioExceptionType.unknown,
        error: error,
        stackTrace: stackTrace,
      );
    }

    return Response<AiReportResponse>(
      data: _responseData,
      headers: _response.headers,
      isRedirect: _response.isRedirect,
      requestOptions: _response.requestOptions,
      redirects: _response.redirects,
      statusCode: _response.statusCode,
      statusMessage: _response.statusMessage,
      extra: _response.extra,
    );
  }
}
