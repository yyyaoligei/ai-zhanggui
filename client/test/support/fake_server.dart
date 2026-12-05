import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

typedef Handler = (int, Object?) Function(RequestOptions req);

/// 不连真服务器：按「方法 路径」返回预设的状态码和 JSON。
class FakeServer implements HttpClientAdapter {
  final Map<String, Handler> routes = {};
  final List<RequestOptions> calls = [];
  bool offline = false;

  void on(String methodAndPath, Handler h) => routes[methodAndPath] = h;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    calls.add(options);
    if (offline) {
      throw DioException.connectionError(requestOptions: options, reason: 'offline');
    }
    final key = '${options.method} ${options.path}';
    final h = routes[key];
    final (code, body) = h == null ? (404, {'detail': 'Not Found'}) : h(options);
    return ResponseBody.fromString(
      jsonEncode(body),
      code,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
