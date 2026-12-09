import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

typedef Json = Map<String, dynamic>;

/// Empty = same origin as the page (the API serves the built app). Set with
/// --dart-define=API_BASE_URL=http://localhost:5000 when running `flutter run` separately.
const String kApiBase = String.fromEnvironment('API_BASE_URL', defaultValue: '');

class ApiException implements Exception {
  final int status;
  final String message;
  final dynamic body;
  ApiException(this.status, this.message, [this.body]);

  /// Validation problems returned by the respond endpoint (list of strings).
  List<String> get errors =>
      body is Map && body['errors'] is List ? List<String>.from(body['errors']) : const [];

  @override
  String toString() => message;
}

class Session extends ChangeNotifier {
  static final Session instance = Session._();
  Session._();

  static const _tokenKey = 'auth_token';

  String? token;
  Json? user;

  bool get loggedIn => token != null && user != null;
  List<String> get roles => List<String>.from(user?['roles'] ?? const []);
  bool get isAdmin => roles.contains('ADMIN') || roles.contains('SUPER_ADMIN');
  bool get isSuperAdmin => roles.contains('SUPER_ADMIN');
  String get name => (user?['name'] ?? '') as String;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    token = prefs.getString(_tokenKey);
    if (token == null) return;
    try {
      user = Json.from(await Api.get('/api/auth/me'));
    } catch (_) {
      token = null;
      user = null;
      await prefs.remove(_tokenKey);
    }
    notifyListeners();
  }

  Future<void> login(String email, String password) async {
    final res = await Api.post('/api/auth/login', {'email': email, 'password': password});
    token = res['token'] as String;
    user = Json.from(res['user']);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token!);
    notifyListeners();
  }

  Future<void> logout() async {
    token = null;
    user = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    notifyListeners();
  }
}

class Api {
  static final http.Client _client = http.Client();

  static Uri _uri(String path, Map<String, dynamic>? query) {
    final base = kApiBase.isEmpty ? Uri.base.resolve(path) : Uri.parse('$kApiBase$path');
    final params = <String, String>{};
    query?.forEach((k, v) {
      if (v != null && '$v'.isNotEmpty) params[k] = '$v';
    });
    return params.isEmpty ? base : base.replace(queryParameters: params);
  }

  static Future<dynamic> _send(String method, String path, {Map<String, dynamic>? query, Object? body}) async {
    final req = http.Request(method, _uri(path, query));
    req.headers['Content-Type'] = 'application/json';
    final token = Session.instance.token;
    if (token != null) req.headers['Authorization'] = 'Bearer $token';
    if (body != null) req.body = jsonEncode(body);

    http.Response res;
    try {
      final streamed = await _client.send(req).timeout(const Duration(seconds: 30));
      res = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw ApiException(0, 'Pelayan tidak bertindak balas. Cuba lagi.');
    } catch (_) {
      throw ApiException(0, 'Tidak dapat menghubungi pelayan.');
    }

    dynamic data;
    if (res.bodyBytes.isNotEmpty) {
      try {
        data = jsonDecode(utf8.decode(res.bodyBytes));
      } catch (_) {
        data = null;
      }
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return data;

    if (res.statusCode == 401 && Session.instance.token != null && !path.startsWith('/api/auth/')) {
      await Session.instance.logout();
    }
    final msg = data is Map && data['message'] != null ? '${data['message']}' : 'Ralat (${res.statusCode})';
    throw ApiException(res.statusCode, msg, data);
  }

  static Future<dynamic> get(String path, {Map<String, dynamic>? query}) => _send('GET', path, query: query);
  static Future<dynamic> post(String path, [Object? body]) => _send('POST', path, body: body ?? {});
  static Future<dynamic> put(String path, Object body) => _send('PUT', path, body: body);
  static Future<dynamic> delete(String path) => _send('DELETE', path);
}
