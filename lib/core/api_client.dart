import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';

/// Error returned by the backend (or a network failure) with a user-friendly message.
class ApiException implements Exception {
  final String message;
  final int? status;
  final String? code;
  final Map<String, dynamic>? body;
  ApiException(this.message, {this.status, this.code, this.body});
  @override
  String toString() => message;
}

/// A file to upload in a multipart request.
class UploadFile {
  final String field;
  final String path;
  UploadFile(this.field, this.path);
}

/// Thin HTTP wrapper: base URL, bearer token, JSON, multipart, timeouts and error mapping.
class ApiClient {
  ApiClient._();
  static final ApiClient instance = ApiClient._();

  String? userToken;
  String? adminToken;

  /// Called when the user session is no longer valid (401).
  void Function()? onUnauthorized;

  static const _timeout = Duration(seconds: 30);

  String get baseUrl => AppConfig.apiBaseUrl.endsWith('/')
      ? AppConfig.apiBaseUrl.substring(0, AppConfig.apiBaseUrl.length - 1)
      : AppConfig.apiBaseUrl;

  Uri _uri(String path, [Map<String, dynamic>? query]) {
    final q = <String, String>{};
    query?.forEach((k, v) {
      if (v != null && v.toString().isNotEmpty) q[k] = v.toString();
    });
    return Uri.parse('$baseUrl/api$path').replace(queryParameters: q.isEmpty ? null : q);
  }

  Map<String, String> _headers({bool admin = false, Map<String, String>? extra, bool json = true}) {
    final h = <String, String>{'Accept': 'application/json'};
    if (json) h['Content-Type'] = 'application/json';
    final t = admin ? adminToken : userToken;
    if (t != null) h['Authorization'] = 'Bearer $t';
    if (extra != null) h.addAll(extra);
    return h;
  }

  /// URL of a private file served through the authenticated /api/files route.
  String fileUrl(String path) => '$baseUrl/api/files/$path';
  Map<String, String> fileHeaders({bool admin = false}) {
    final t = admin ? adminToken : userToken;
    return t == null ? {} : {'Authorization': 'Bearer $t'};
  }

  Future<Map<String, dynamic>> get(String path, {Map<String, dynamic>? query, bool admin = false}) =>
      _send(() => http.get(_uri(path, query), headers: _headers(admin: admin)), admin);

  Future<Map<String, dynamic>> post(String path, {Object? body, bool admin = false, Map<String, String>? headers}) =>
      _send(() => http.post(_uri(path), headers: _headers(admin: admin, extra: headers), body: jsonEncode(body ?? {})), admin);

  Future<Map<String, dynamic>> put(String path, {Object? body, bool admin = false, Map<String, String>? headers}) =>
      _send(() => http.put(_uri(path), headers: _headers(admin: admin, extra: headers), body: jsonEncode(body ?? {})), admin);

  Future<Map<String, dynamic>> delete(String path, {bool admin = false, Map<String, String>? headers}) =>
      _send(() => http.delete(_uri(path), headers: _headers(admin: admin, extra: headers)), admin);

  /// multipart/form-data request (used for every image upload).
  Future<Map<String, dynamic>> multipart(
    String method,
    String path, {
    Map<String, String> fields = const {},
    List<UploadFile> files = const [],
    bool admin = false,
    Map<String, String>? headers,
  }) {
    return _send(() async {
      final req = http.MultipartRequest(method, _uri(path));
      req.headers.addAll(_headers(admin: admin, extra: headers, json: false));
      req.fields.addAll(fields);
      for (final f in files) {
        req.files.add(await http.MultipartFile.fromPath(f.field, f.path));
      }
      final streamed = await req.send().timeout(const Duration(seconds: 90));
      return http.Response.fromStream(streamed);
    }, admin);
  }

  Future<Map<String, dynamic>> _send(Future<http.Response> Function() call, bool admin) async {
    http.Response res;
    try {
      res = await call().timeout(const Duration(seconds: 95));
    } on SocketException {
      throw ApiException('Cannot reach the Smart Serve server. Check your internet connection and API_BASE_URL.');
    } on TimeoutException {
      throw ApiException('The server took too long to respond. Please try again.');
    } on http.ClientException {
      throw ApiException('Network error. Please try again.');
    }
    Map<String, dynamic> data = {};
    if (res.body.isNotEmpty) {
      try {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) data = decoded;
      } catch (_) {
        data = {'error': 'Unexpected server response (${res.statusCode})'};
      }
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return data;
    if (res.statusCode == 401 && !admin && data['code'] == 'UNAUTHENTICATED') onUnauthorized?.call();
    throw ApiException(
      (data['error'] ?? 'Request failed (${res.statusCode})').toString(),
      status: res.statusCode,
      code: data['code']?.toString(),
      body: data,
    );
  }

  /// Unused timeout constant kept for readability of the class API.
  Duration get defaultTimeout => _timeout;
}
