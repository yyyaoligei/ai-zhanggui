import 'package:dio/dio.dart';

/// 服务器报的错，message 是给人看的中文。
class ApiError implements Exception {
  ApiError(this.message, {this.status, this.offline = false});
  final String message;
  final int? status;
  final bool offline;

  @override
  String toString() => message;
}

class Me {
  Me({required this.staffId, required this.name, required this.role, required this.token});
  final int staffId;
  final String name;
  final String role;
  final String token;

  bool get isOwner => role == 'owner';
}

/// 跟 AI掌柜 服务器说话。金额都是「分」。
class ApiClient {
  ApiClient({required String baseUrl, this.token, HttpClientAdapter? adapter})
      : _dio = Dio(BaseOptions(
          baseUrl: baseUrl,
          connectTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 20),
        )) {
    if (adapter != null) _dio.httpClientAdapter = adapter;
  }

  final Dio _dio;
  String? token;

  String get baseUrl => _dio.options.baseUrl;

  Future<Me> login(String name, String pin) async {
    final j = await post('/auth/login', {'name': name, 'pin': pin}) as Map<String, dynamic>;
    token = j['token'] as String;
    return Me(staffId: j['staff_id'] as int, name: j['name'] as String, role: j['role'] as String, token: token!);
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      _send(() => _dio.get(path, queryParameters: query, options: _opts()));

  Future<dynamic> post(String path, [Object? body]) => _send(() => _dio.post(path, data: body, options: _opts()));

  Future<dynamic> put(String path, [Object? body]) => _send(() => _dio.put(path, data: body, options: _opts()));

  Options _opts() => Options(headers: {if (token != null) 'Authorization': 'Bearer $token'});

  Future<dynamic> _send(Future<Response<dynamic>> Function() call) async {
    try {
      final r = await call();
      return r.data;
    } on DioException catch (e) {
      throw _toError(e);
    }
  }

  static ApiError _toError(DioException e) {
    final r = e.response;
    if (r == null) {
      return ApiError('连不上服务器，请检查服务器地址和网络', offline: true);
    }
    final detail = r.data is Map ? (r.data as Map)['detail'] : null;
    if (detail is String) return ApiError(detail, status: r.statusCode);
    if (detail is List && detail.isNotEmpty) {
      final loc = (detail.first as Map)['loc'];
      final field = loc is List && loc.isNotEmpty ? loc.last : '';
      return ApiError('填写的内容不对（$field）', status: r.statusCode);
    }
    return ApiError('服务器出错了（${r.statusCode}）', status: r.statusCode);
  }
}
