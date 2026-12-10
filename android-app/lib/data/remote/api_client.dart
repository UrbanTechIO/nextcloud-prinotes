import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../core/constants/app_constants.dart';
import 'server_trust.dart';

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient());

/// Why a connection test failed, so the user is told what to fix.
enum ConnectionProblem {
  untrustedCertificate,
  secureFailed,
  wrongPassword,
  blocked,
  appNotFound,
  serverNotFound,
  unreachable,
  timeout,
  other,
}

class ConnectionResult {
  final ConnectionProblem? problem;
  final int? status;

  /// The server's certificate, when the only problem is that the phone does not know it.
  final ServerCertificate? certificate;
  const ConnectionResult({this.problem, this.status, this.certificate});

  bool get ok => problem == null;

  String get message => switch (problem) {
        null => 'Connected.',
        ConnectionProblem.untrustedCertificate =>
          "The server's certificate is not trusted (self-signed or from your own authority). Connect again and choose Trust to accept it.",
        ConnectionProblem.secureFailed =>
          'A secure connection could not be set up. Check that the address and port really use https.',
        ConnectionProblem.wrongPassword =>
          'The server refused the username or app password. Use your login name and a new app password.',
        ConnectionProblem.blocked =>
          'The server is refusing attempts for now, often after several wrong passwords. Wait a few minutes.',
        ConnectionProblem.appNotFound =>
          'PriNotes was not found at this address. Check the URL, and that the PriNotes app is enabled in Nextcloud.',
        ConnectionProblem.serverNotFound =>
          'No server with this name was found. Check the spelling, and that your VPN is connected if you use one.',
        ConnectionProblem.unreachable =>
          'The server could not be reached. Check the port, your network and your VPN.',
        ConnectionProblem.timeout => 'The server did not answer in time. Check your network and your VPN.',
        ConnectionProblem.other => 'The server answered with an error${status == null ? '' : ' ($status)'}.',
      };
}

class ApiClient {
  Dio? _dio;
  final _storage = const FlutterSecureStorage();

  Future<Dio> _getDio() async {
    if (_dio != null) return _dio!;

    final serverUrl = await _storage.read(key: AppConstants.serverUrlKey) ?? '';
    final username  = await _storage.read(key: AppConstants.usernameKey) ?? '';
    final password  = await _storage.read(key: AppConstants.appPasswordKey) ?? '';

    final credentials = base64Encode(utf8.encode('$username:$password'));

    _dio = Dio(BaseOptions(
      baseUrl: '$serverUrl${AppConstants.apiBase}',
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 60),
      headers: {
        'Authorization': 'Basic $credentials',
        'OCS-APIRequest': 'true',
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    ));

    final trusted = await _trusted();
    if (trusted != null) _dio!.httpClientAdapter = trustingAdapter(trusted);

    _dio!.interceptors.add(InterceptorsWrapper(
      onError: (error, handler) {
        // Invalidate cached client on auth failure so next call re-reads credentials
        if (error.response?.statusCode == 401 || error.response?.statusCode == 403) {
          _dio = null;
        }
        handler.next(error);
      },
    ));

    return _dio!;
  }

  void reset() => _dio = null;

  Future<dynamic> get(String path, {Map<String, dynamic>? params}) async {
    final dio = await _getDio();
    final response = await dio.get(path, queryParameters: params);
    return _unwrap(response.data);
  }

  Future<dynamic> post(String path, dynamic data) async {
    final dio = await _getDio();
    final response = await dio.post(path, data: data);
    return _unwrap(response.data);
  }

  Future<dynamic> put(String path, dynamic data) async {
    final dio = await _getDio();
    final response = await dio.put(path, data: data);
    return _unwrap(response.data);
  }

  /// Sends a file (multipart form). Throws on any failure.
  Future<void> postForm(String path, FormData data) async {
    final dio = await _getDio();
    await dio.post(path, data: data, options: Options(contentType: Headers.multipartFormDataContentType));
  }

  /// A file's bytes, or null when the server says it does not exist.
  Future<List<int>?> getBytes(String path) async {
    final dio = await _getDio();
    try {
      final r = await dio.get<List<int>>(path, options: Options(responseType: ResponseType.bytes, headers: {'Accept': '*/*'}));
      // An error page in place of the file (the server answers some errors with a 200 and an XML or JSON body).
      final type = r.headers.value('content-type') ?? '';
      if (type.contains('xml') || type.contains('json') || type.contains('html')) return null;
      return r.data;
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      rethrow;
    }
  }

  Future<void> delete(String path, {Map<String, dynamic>? params}) async {
    final dio = await _getDio();
    await dio.delete(path, queryParameters: params);
  }

  Future<TrustedCert?> _trusted() async {
    try {
      return TrustedCert.decode(await _storage.read(key: AppConstants.trustedCertKey));
    } catch (_) {
      return null;
    }
  }

  /// Remembers the certificate the user accepted, for its server only.
  Future<void> trustCertificate(TrustedCert cert) async {
    await _storage.write(key: AppConstants.trustedCertKey, value: cert.encode());
    reset();
  }

  /// Tries the server with these details. [trust] is the accepted certificate; by default the stored one.
  Future<ConnectionResult> testConnection(String serverUrl, String username, String password,
      {TrustedCert? trust}) async {
    final url = Uri.tryParse(serverUrl);
    if (url == null || url.host.isEmpty) return const ConnectionResult(problem: ConnectionProblem.serverNotFound);
    try {
      final credentials = base64Encode(utf8.encode('$username:$password'));
      final testDio = Dio(BaseOptions(
        baseUrl: '$serverUrl${AppConstants.apiBase}',
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 20),
        headers: {
          'Authorization': 'Basic $credentials',
          'OCS-APIRequest': 'true',
        },
      ));
      final trusted = trust ?? await _trusted();
      if (trusted != null) testDio.httpClientAdapter = trustingAdapter(trusted);
      final response = await testDio.get(AppConstants.notebooksPath);
      // A web page instead of data: this address is not the Nextcloud that has PriNotes.
      if ((response.headers.value('content-type') ?? '').contains('text/html')) {
        return const ConnectionResult(problem: ConnectionProblem.appNotFound);
      }
      return const ConnectionResult();
    } on DioException catch (e) {
      return _explain(e, url);
    } catch (_) {
      return const ConnectionResult(problem: ConnectionProblem.other);
    }
  }

  Future<ConnectionResult> _explain(DioException e, Uri url) async {
    final status = e.response?.statusCode;
    if (status != null) {
      final problem = switch (status) {
        401 => ConnectionProblem.wrongPassword,
        404 => ConnectionProblem.appNotFound,
        429 => ConnectionProblem.blocked,
        _ => ConnectionProblem.other,
      };
      return ConnectionResult(problem: problem, status: status);
    }
    if (e.type == DioExceptionType.connectionTimeout || e.type == DioExceptionType.receiveTimeout) {
      return const ConnectionResult(problem: ConnectionProblem.timeout);
    }
    final cause = e.error;
    if (cause is TlsException || e.type == DioExceptionType.badCertificate) {
      final certificate = await fetchCertificate(url);
      return certificate == null
          ? const ConnectionResult(problem: ConnectionProblem.secureFailed)
          : ConnectionResult(problem: ConnectionProblem.untrustedCertificate, certificate: certificate);
    }
    if (cause is SocketException) {
      final noSuchHost = cause.message.contains('host lookup');
      return ConnectionResult(problem: noSuchHost ? ConnectionProblem.serverNotFound : ConnectionProblem.unreachable);
    }
    return const ConnectionResult(problem: ConnectionProblem.unreachable);
  }

  dynamic _unwrap(dynamic data) {
    // Nextcloud OCS wraps responses: { ocs: { data: [...] } }
    if (data is Map && data.containsKey('ocs')) {
      return data['ocs']['data'];
    }
    return data;
  }
}
