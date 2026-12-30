import 'package:dio/dio.dart';

/// Dio boundary shared by the API clients. Error presentation and session
/// selection are supplied by the app, so the transport needs no widget state.
class RequestTransport {
  RequestTransport({
    required this._client,
    required this._errorMessage,
    required this._onPostError,
  });

  final Dio Function() _client;
  final Future<String> Function(DioException) _errorMessage;
  final void Function(DioException) _onPostError;

  Future<Response> _send(
    Future<Response> Function(Dio) dispatch, {
    bool notify = false,
  }) async {
    try {
      return await dispatch(_client());
    } on DioException catch (error) {
      if (notify) _onPostError(error);
      return Response(
        data: {'message': await _errorMessage(error)},
        statusCode: error.response?.statusCode ?? -1,
        requestOptions: error.requestOptions,
      );
    }
  }

  Future<Response> get<T>(
    String url, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) => _send(
    (client) => client.get<T>(
      url,
      queryParameters: queryParameters,
      options: options,
      cancelToken: cancelToken,
    ),
  );

  Future<Response> post<T>(
    String url, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
  }) => _send(
    (client) => client.post<T>(
      url,
      data: data,
      queryParameters: queryParameters,
      options: options,
      cancelToken: cancelToken,
      onSendProgress: onSendProgress,
    ),
    notify: true,
  );

  Future<Response> request<T>(
    String url, {
    Map<String, dynamic>? queryParameters,
    Object? data,
    Options? options,
    CancelToken? cancelToken,
  }) => _send(
    (client) => client.request<T>(
      url,
      data: data,
      queryParameters: queryParameters,
      options: options,
      cancelToken: cancelToken,
    ),
  );

  Future<Response> downloadFile(
    String urlPath,
    String savePath, {
    CancelToken? cancelToken,
  }) => _send(
    (client) => client.download(urlPath, savePath, cancelToken: cancelToken),
  );
}
