import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  const ApiException(this.message, [this.statusCode]);
  @override
  String toString() => message;
}

class ApiClient {
  ApiClient._();
  static final ApiClient instance = ApiClient._();

  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://api-indol-five-31.vercel.app',
  );
  static const String _tokenKey = 'api_access_token';
  static const String _userKey = 'api_user_cache';
  final http.Client _http = http.Client();

  Future<String?> get _token async => (await SharedPreferences.getInstance()).getString(_tokenKey);

  Future<Map<String, String>> _headers({bool authenticated = true}) async {
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (authenticated) {
      final token = await _token;
      if (token != null) headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  Future<dynamic> _request(String method, String path, {Object? body, bool authenticated = true}) async {
    final uri = baseUrl.isEmpty ? Uri.base.resolve(path) : Uri.parse('$baseUrl$path');
    final headers = await _headers(authenticated: authenticated);
    late http.Response response;
    try {
      switch (method) {
        case 'GET': response = await _http.get(uri, headers: headers).timeout(const Duration(seconds: 8)); break;
        case 'POST': response = await _http.post(uri, headers: headers, body: jsonEncode(body)).timeout(const Duration(seconds: 8)); break;
        case 'PATCH': response = await _http.patch(uri, headers: headers, body: jsonEncode(body)).timeout(const Duration(seconds: 8)); break;
        case 'PUT': response = await _http.put(uri, headers: headers, body: jsonEncode(body)).timeout(const Duration(seconds: 8)); break;
        case 'DELETE': response = await _http.delete(uri, headers: headers).timeout(const Duration(seconds: 8)); break;
        default: throw ApiException('Método HTTP não suportado.');
      }
    } catch (error) {
      if (error is ApiException) rethrow;
      throw const ApiException('Não foi possível conectar à API. Confira o endereço e se o servidor está ativo.');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      var message = 'Erro na API (${response.statusCode}).';
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map && decoded['detail'] != null) message = decoded['detail'].toString();
      } catch (_) {}
      throw ApiException(message, response.statusCode);
    }
    if (response.statusCode == 204 || response.body.isEmpty) return null;
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  Future<Map<String, dynamic>> register({required String nome, required String email, required String senha, String cpf = '', String telefone = '', String endereco = '', String cep = '', String numero = ''}) async {
    final result = Map<String, dynamic>.from(await _request('POST', '/auth/register', authenticated: false, body: {
      'nome': nome, 'email': email, 'cpf': cpf, 'senha': senha, 'telefone': telefone, 'endereco': endereco, 'cep': cep, 'numero': numero,
    }));
    await _saveSession(result);
    return Map<String, dynamic>.from(result['usuario']);
  }

  Future<Map<String, dynamic>> login(String email, String senha, {String? expectedType}) async {
    final result = Map<String, dynamic>.from(await _request('POST', '/auth/login', authenticated: false, body: {'email': email, 'senha': senha}));
    final user = Map<String, dynamic>.from(result['usuario']);
    if (expectedType != null && user['tipo'] != expectedType) {
      throw const ApiException('Este acesso não corresponde ao perfil selecionado.');
    }
    await _saveSession(result);
    return user;
  }

  Future<void> _saveSession(Map<String, dynamic> result) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, result['access_token'] as String);
    await prefs.setString(_userKey, jsonEncode(result['usuario']));
  }

  Future<Map<String, dynamic>?> currentUser({bool refresh = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_tokenKey);
    if (token == null) return null;
    final cached = prefs.getString(_userKey);
    if (!refresh && cached != null) return Map<String, dynamic>.from(jsonDecode(cached));
    try {
      final user = Map<String, dynamic>.from(await _request('GET', '/auth/me'));
      await prefs.setString(_userKey, jsonEncode(user));
      return user;
    } on ApiException catch (error) {
      if (error.statusCode == 401) {
        await logout();
        return null;
      }
      if (!refresh) return null;
      return cached == null ? null : Map<String, dynamic>.from(jsonDecode(cached));
    }
  }

  Future<Map<String, dynamic>> updateProfile(Map<String, dynamic> values) async {
    final user = Map<String, dynamic>.from(await _request('PATCH', '/auth/me', body: values));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_userKey, jsonEncode(user));
    return user;
  }

  Future<List<Map<String, dynamic>>> users() async => _asMapList(await _request('GET', '/users'));
  Future<Map<String, dynamic>> createUser(Map<String, dynamic> values) async => Map<String, dynamic>.from(await _request('POST', '/users', body: values));
  Future<List<Map<String, dynamic>>> drivers() async => _asMapList(await _request('GET', '/drivers'));
  Future<List<Map<String, dynamic>>> supportMessages() async => _asMapList(await _request('GET', '/support/messages'));
  Future<void> sendSupportMessage(String message) async {
    await _request('POST', '/support/messages', body: {'mensagem': message});
  }
  Future<Map<String, dynamic>> updateUser(int id, Map<String, dynamic> values) async => Map<String, dynamic>.from(await _request('PATCH', '/users/$id', body: values));
  Future<void> deleteUser(int id) async { await _request('DELETE', '/users/$id'); }
  Future<List<Map<String, dynamic>>> routes() async => _asMapList(await _request('GET', '/routes'));
  Future<Map<String, dynamic>> createRoute(Map<String, dynamic> values) async => Map<String, dynamic>.from(await _request('POST', '/routes', body: values));
  Future<Map<String, dynamic>> updateRoute(int id, Map<String, dynamic> values) async => Map<String, dynamic>.from(await _request('PUT', '/routes/$id', body: values));
  Future<void> deleteRoute(int id) async { await _request('DELETE', '/routes/$id'); }
  Future<List<Map<String, dynamic>>> calendar(DateTime day) async => _asMapList(await _request('GET', '/calendar?dia=${day.toIso8601String().substring(0, 10)}'));
  Future<List<Map<String, dynamic>>> driverRuns() async => _asMapList(await _request('GET', '/driver/runs'));
  Future<Map<String, dynamic>> startRoute(int id) async => Map<String, dynamic>.from(await _request('POST', '/routes/$id/start', body: const {}));
  Future<void> finishRoute(int id) async { await _request('POST', '/routes/$id/finish', body: const {}); }
  Future<Map<String, dynamic>?> latestTruckLocation({int? routeId}) async {
    final suffix = routeId == null ? '' : '?route_id=$routeId';
    final result = await _request('GET', '/locations/latest$suffix');
    return result == null ? null : Map<String, dynamic>.from(result);
  }
  Future<List<Map<String, dynamic>>> activeTruckLocations() async => _asMapList(await _request('GET', '/locations/active'));
  Future<void> recordLocation(int runId, double latitude, double longitude) async {
    await _request('POST', '/locations', body: {'percurso_id': runId, 'latitude': latitude, 'longitude': longitude});
  }
  Future<List<Map<String, dynamic>>> locationHistory(int runId) async => _asMapList(await _request('GET', '/locations/history/$runId'));
  Future<Map<String, dynamic>> matchedLocationHistory(int runId) async => Map<String, dynamic>.from(await _request('GET', '/locations/matched/$runId'));
  Future<List<Map<String, dynamic>>> specialRequests() async => _asMapList(await _request('GET', '/special-collections'));
  Future<Uint8List> specialRequestImage(int id) async {
    final uri = Uri.parse('$baseUrl/special-collections/$id/image');
    final headers = await _headers();
    late http.Response response;
    try {
      response = await _http.get(uri, headers: headers).timeout(const Duration(seconds: 15));
    } catch (_) {
      throw const ApiException('Não foi possível carregar a foto da solicitação.');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException('Não foi possível carregar a foto (${response.statusCode}).', response.statusCode);
    }
    return response.bodyBytes;
  }
  Future<void> createSpecialRequest({required String descricao, required String endereco, required String imagem}) async {
    await _request('POST', '/special-collections', body: {'descricao': descricao, 'endereco': endereco, 'imagem_base64': imagem});
  }
  Future<void> updateSpecialRequest(int id, String description, String address, String image) async {
    await _request('PUT', '/special-collections/$id', body: {'descricao': description, 'endereco': address, 'imagem_base64': image});
  }
  Future<void> deleteSpecialRequest(int id) async { await _request('DELETE', '/special-collections/$id'); }
  Future<void> answerSpecialRequest(int id, Map<String, dynamic> values) async { await _request('PATCH', '/special-collections/$id', body: values); }
  Future<List<Map<String, dynamic>>> notifications() async => _asMapList(await _request('GET', '/notifications'));
  Future<void> publishNotification(String title, String message, {int? userId}) async {
    await _request('POST', '/notifications', body: {'titulo': title, 'mensagem': message, 'usuario_id': userId});
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_userKey);
  }

  List<Map<String, dynamic>> _asMapList(dynamic value) => (value as List).map((item) => Map<String, dynamic>.from(item)).toList();
}
