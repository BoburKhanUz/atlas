//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

import 'dart:async';

import 'package:built_value/json_object.dart';
import 'package:built_value/serializer.dart';
import 'package:dio/dio.dart';

import 'package:atlas_api/src/api_util.dart';
import 'package:atlas_api/src/model/apple_notification_request.dart';
import 'package:atlas_api/src/model/click_callback_response.dart';
import 'package:atlas_api/src/model/ok_response.dart';
import 'package:atlas_api/src/model/payme_request.dart';
import 'package:atlas_api/src/model/payme_response.dart';
import 'package:atlas_api/src/model/pub_sub_push_request.dart';
import 'package:atlas_api/src/model/webhook_error.dart';

class PaymentsApi {
  final Dio _dio;

  final Serializers _serializers;

  const PaymentsApi(this._dio, this._serializers);

  /// App Store Server Notifications V2
  /// The signedPayload is verified (the certificate chain to Apple Root CA - G3, the signature, the bundle id, the environment) before anything is read from it. Served by hand.
  ///
  /// Parameters:
  /// * [appleNotificationRequest]
  /// * [cancelToken] - A [CancelToken] that can be used to cancel the operation
  /// * [headers] - Can be used to add additional headers to the request
  /// * [extras] - Can be used to add flags to the request
  /// * [validateStatus] - A [ValidateStatus] callback that can be used to determine request success based on the HTTP status of the response
  /// * [onSendProgress] - A [ProgressCallback] that can be used to get the send progress
  /// * [onReceiveProgress] - A [ProgressCallback] that can be used to get the receive progress
  ///
  /// Returns a [Future] containing a [Response] with a [OkResponse] as data
  /// Throws [DioException] if API call or serialization fails
  Future<Response<OkResponse>> appStoreNotification({
    required AppleNotificationRequest appleNotificationRequest,
    CancelToken? cancelToken,
    Map<String, dynamic>? headers,
    Map<String, dynamic>? extra,
    ValidateStatus? validateStatus,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  }) async {
    final _path = r'/api/v1/payments/apple/notifications';
    final _options = Options(
      method: r'POST',
      headers: <String, dynamic>{...?headers},
      extra: <String, dynamic>{'secure': <Map<String, String>>[], ...?extra},
      contentType: 'application/json',
      validateStatus: validateStatus,
    );

    dynamic _bodyData;

    try {
      const _type = FullType(AppleNotificationRequest);
      _bodyData = _serializers.serialize(appleNotificationRequest, specifiedType: _type);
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

    OkResponse? _responseData;

    try {
      final rawResponse = _response.data;
      _responseData = rawResponse == null
          ? null
          : _serializers.deserialize(rawResponse, specifiedType: const FullType(OkResponse)) as OkResponse;
    } catch (error, stackTrace) {
      throw DioException(
        requestOptions: _response.requestOptions,
        response: _response,
        type: DioExceptionType.unknown,
        error: error,
        stackTrace: stackTrace,
      );
    }

    return Response<OkResponse>(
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

  /// Click SHOP API: complete
  /// Checks the signature and the prepared transaction; Click&#39;s error &lt; 0 cancels it (-9); success pays the order and gives the Premium once (a repeated complete answers the same and changes nothing). Served by hand.
  ///
  /// Parameters:
  /// * [clickTransId]
  /// * [serviceId]
  /// * [merchantTransId] - Our order id.
  /// * [amount] - So‘m, as Click writes it (1000 or 1000.00).
  /// * [action]
  /// * [error]
  /// * [signTime]
  /// * [signString]
  /// * [clickPaydocId]
  /// * [merchantPrepareId]
  /// * [errorNote]
  /// * [cancelToken] - A [CancelToken] that can be used to cancel the operation
  /// * [headers] - Can be used to add additional headers to the request
  /// * [extras] - Can be used to add flags to the request
  /// * [validateStatus] - A [ValidateStatus] callback that can be used to determine request success based on the HTTP status of the response
  /// * [onSendProgress] - A [ProgressCallback] that can be used to get the send progress
  /// * [onReceiveProgress] - A [ProgressCallback] that can be used to get the receive progress
  ///
  /// Returns a [Future] containing a [Response] with a [ClickCallbackResponse] as data
  /// Throws [DioException] if API call or serialization fails
  Future<Response<ClickCallbackResponse>> clickComplete({
    required String clickTransId,
    required String serviceId,
    required String merchantTransId,
    required String amount,
    required String action,
    required String error,
    required String signTime,
    required String signString,
    String? clickPaydocId,
    String? merchantPrepareId,
    String? errorNote,
    CancelToken? cancelToken,
    Map<String, dynamic>? headers,
    Map<String, dynamic>? extra,
    ValidateStatus? validateStatus,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  }) async {
    final _path = r'/api/v1/payments/click/complete';
    final _options = Options(
      method: r'POST',
      headers: <String, dynamic>{...?headers},
      extra: <String, dynamic>{'secure': <Map<String, String>>[], ...?extra},
      contentType: 'application/x-www-form-urlencoded',
      validateStatus: validateStatus,
    );

    dynamic _bodyData;

    try {
      _bodyData = <String, dynamic>{
        r'click_trans_id': encodeQueryParameter(_serializers, clickTransId, const FullType(String)),
        r'service_id': encodeQueryParameter(_serializers, serviceId, const FullType(String)),
        if (clickPaydocId != null)
          r'click_paydoc_id': encodeQueryParameter(_serializers, clickPaydocId, const FullType(String)),
        r'merchant_trans_id': encodeQueryParameter(_serializers, merchantTransId, const FullType(String)),
        if (merchantPrepareId != null)
          r'merchant_prepare_id': encodeQueryParameter(_serializers, merchantPrepareId, const FullType(String)),
        r'amount': encodeQueryParameter(_serializers, amount, const FullType(String)),
        r'action': encodeQueryParameter(_serializers, action, const FullType(String)),
        r'error': encodeQueryParameter(_serializers, error, const FullType(String)),
        if (errorNote != null) r'error_note': encodeQueryParameter(_serializers, errorNote, const FullType(String)),
        r'sign_time': encodeQueryParameter(_serializers, signTime, const FullType(String)),
        r'sign_string': encodeQueryParameter(_serializers, signString, const FullType(String)),
      };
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

    ClickCallbackResponse? _responseData;

    try {
      final rawResponse = _response.data;
      _responseData = rawResponse == null
          ? null
          : _serializers.deserialize(rawResponse, specifiedType: const FullType(ClickCallbackResponse))
                as ClickCallbackResponse;
    } catch (error, stackTrace) {
      throw DioException(
        requestOptions: _response.requestOptions,
        response: _response,
        type: DioExceptionType.unknown,
        error: error,
        stackTrace: stackTrace,
      );
    }

    return Response<ClickCallbackResponse>(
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

  /// Click SHOP API: prepare
  /// Checks the signature (MD5 sign_string with the secret key, compared in constant time), the order and the amount, and records Click&#39;s transaction (merchant_prepare_id). Served by hand.
  ///
  /// Parameters:
  /// * [clickTransId]
  /// * [serviceId]
  /// * [merchantTransId] - Our order id.
  /// * [amount] - So‘m, as Click writes it (1000 or 1000.00).
  /// * [action]
  /// * [error]
  /// * [signTime]
  /// * [signString]
  /// * [clickPaydocId]
  /// * [merchantPrepareId]
  /// * [errorNote]
  /// * [cancelToken] - A [CancelToken] that can be used to cancel the operation
  /// * [headers] - Can be used to add additional headers to the request
  /// * [extras] - Can be used to add flags to the request
  /// * [validateStatus] - A [ValidateStatus] callback that can be used to determine request success based on the HTTP status of the response
  /// * [onSendProgress] - A [ProgressCallback] that can be used to get the send progress
  /// * [onReceiveProgress] - A [ProgressCallback] that can be used to get the receive progress
  ///
  /// Returns a [Future] containing a [Response] with a [ClickCallbackResponse] as data
  /// Throws [DioException] if API call or serialization fails
  Future<Response<ClickCallbackResponse>> clickPrepare({
    required String clickTransId,
    required String serviceId,
    required String merchantTransId,
    required String amount,
    required String action,
    required String error,
    required String signTime,
    required String signString,
    String? clickPaydocId,
    String? merchantPrepareId,
    String? errorNote,
    CancelToken? cancelToken,
    Map<String, dynamic>? headers,
    Map<String, dynamic>? extra,
    ValidateStatus? validateStatus,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  }) async {
    final _path = r'/api/v1/payments/click/prepare';
    final _options = Options(
      method: r'POST',
      headers: <String, dynamic>{...?headers},
      extra: <String, dynamic>{'secure': <Map<String, String>>[], ...?extra},
      contentType: 'application/x-www-form-urlencoded',
      validateStatus: validateStatus,
    );

    dynamic _bodyData;

    try {
      _bodyData = <String, dynamic>{
        r'click_trans_id': encodeQueryParameter(_serializers, clickTransId, const FullType(String)),
        r'service_id': encodeQueryParameter(_serializers, serviceId, const FullType(String)),
        if (clickPaydocId != null)
          r'click_paydoc_id': encodeQueryParameter(_serializers, clickPaydocId, const FullType(String)),
        r'merchant_trans_id': encodeQueryParameter(_serializers, merchantTransId, const FullType(String)),
        if (merchantPrepareId != null)
          r'merchant_prepare_id': encodeQueryParameter(_serializers, merchantPrepareId, const FullType(String)),
        r'amount': encodeQueryParameter(_serializers, amount, const FullType(String)),
        r'action': encodeQueryParameter(_serializers, action, const FullType(String)),
        r'error': encodeQueryParameter(_serializers, error, const FullType(String)),
        if (errorNote != null) r'error_note': encodeQueryParameter(_serializers, errorNote, const FullType(String)),
        r'sign_time': encodeQueryParameter(_serializers, signTime, const FullType(String)),
        r'sign_string': encodeQueryParameter(_serializers, signString, const FullType(String)),
      };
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

    ClickCallbackResponse? _responseData;

    try {
      final rawResponse = _response.data;
      _responseData = rawResponse == null
          ? null
          : _serializers.deserialize(rawResponse, specifiedType: const FullType(ClickCallbackResponse))
                as ClickCallbackResponse;
    } catch (error, stackTrace) {
      throw DioException(
        requestOptions: _response.requestOptions,
        response: _response,
        type: DioExceptionType.unknown,
        error: error,
        stackTrace: stackTrace,
      );
    }

    return Response<ClickCallbackResponse>(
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

  /// Google Play real-time developer notifications (Pub/Sub push)
  /// Authorization: Bearer with Google&#39;s OIDC token for the configured audience and service account. The notification is a hint: the server asks the Play Developer API for the purchase&#39;s state. Served by hand.
  ///
  /// Parameters:
  /// * [pubSubPushRequest]
  /// * [cancelToken] - A [CancelToken] that can be used to cancel the operation
  /// * [headers] - Can be used to add additional headers to the request
  /// * [extras] - Can be used to add flags to the request
  /// * [validateStatus] - A [ValidateStatus] callback that can be used to determine request success based on the HTTP status of the response
  /// * [onSendProgress] - A [ProgressCallback] that can be used to get the send progress
  /// * [onReceiveProgress] - A [ProgressCallback] that can be used to get the receive progress
  ///
  /// Returns a [Future] containing a [Response] with a [OkResponse] as data
  /// Throws [DioException] if API call or serialization fails
  Future<Response<OkResponse>> googlePlayNotification({
    required PubSubPushRequest pubSubPushRequest,
    CancelToken? cancelToken,
    Map<String, dynamic>? headers,
    Map<String, dynamic>? extra,
    ValidateStatus? validateStatus,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  }) async {
    final _path = r'/api/v1/payments/google/rtdn';
    final _options = Options(
      method: r'POST',
      headers: <String, dynamic>{...?headers},
      extra: <String, dynamic>{'secure': <Map<String, String>>[], ...?extra},
      contentType: 'application/json',
      validateStatus: validateStatus,
    );

    dynamic _bodyData;

    try {
      const _type = FullType(PubSubPushRequest);
      _bodyData = _serializers.serialize(pubSubPushRequest, specifiedType: _type);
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

    OkResponse? _responseData;

    try {
      final rawResponse = _response.data;
      _responseData = rawResponse == null
          ? null
          : _serializers.deserialize(rawResponse, specifiedType: const FullType(OkResponse)) as OkResponse;
    } catch (error, stackTrace) {
      throw DioException(
        requestOptions: _response.requestOptions,
        response: _response,
        type: DioExceptionType.unknown,
        error: error,
        stackTrace: stackTrace,
      );
    }

    return Response<OkResponse>(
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

  /// Payme Merchant API (JSON-RPC 2.0)
  /// Authorization: Basic with the login Paycom and the merchant key (compared in constant time). Served by hand: every answer is HTTP 200 with result or error.
  ///
  /// Parameters:
  /// * [paymeRequest]
  /// * [cancelToken] - A [CancelToken] that can be used to cancel the operation
  /// * [headers] - Can be used to add additional headers to the request
  /// * [extras] - Can be used to add flags to the request
  /// * [validateStatus] - A [ValidateStatus] callback that can be used to determine request success based on the HTTP status of the response
  /// * [onSendProgress] - A [ProgressCallback] that can be used to get the send progress
  /// * [onReceiveProgress] - A [ProgressCallback] that can be used to get the receive progress
  ///
  /// Returns a [Future] containing a [Response] with a [PaymeResponse] as data
  /// Throws [DioException] if API call or serialization fails
  Future<Response<PaymeResponse>> paymeMerchantApi({
    required PaymeRequest paymeRequest,
    CancelToken? cancelToken,
    Map<String, dynamic>? headers,
    Map<String, dynamic>? extra,
    ValidateStatus? validateStatus,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  }) async {
    final _path = r'/api/v1/payments/payme';
    final _options = Options(
      method: r'POST',
      headers: <String, dynamic>{...?headers},
      extra: <String, dynamic>{'secure': <Map<String, String>>[], ...?extra},
      contentType: 'application/json',
      validateStatus: validateStatus,
    );

    dynamic _bodyData;

    try {
      const _type = FullType(PaymeRequest);
      _bodyData = _serializers.serialize(paymeRequest, specifiedType: _type);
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

    PaymeResponse? _responseData;

    try {
      final rawResponse = _response.data;
      _responseData = rawResponse == null
          ? null
          : _serializers.deserialize(rawResponse, specifiedType: const FullType(PaymeResponse)) as PaymeResponse;
    } catch (error, stackTrace) {
      throw DioException(
        requestOptions: _response.requestOptions,
        response: _response,
        type: DioExceptionType.unknown,
        error: error,
        stackTrace: stackTrace,
      );
    }

    return Response<PaymeResponse>(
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
