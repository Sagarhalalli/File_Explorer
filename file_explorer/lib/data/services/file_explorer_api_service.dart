import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../domain/models/directory_listing.dart';
import '../../domain/models/explorer_options.dart';
import '../../domain/models/fs_entry.dart';

/// Top-level JSON parser suitable for [compute] on large directory responses.
DirectoryListing _parseDirectoryListing(String body) {
  final map = jsonDecode(body) as Map<String, dynamic>;
  return DirectoryListing.fromJson(map);
}

/// Exception thrown when the local File Explorer backend returns an error.
class ApiException implements Exception {
  const ApiException(
    this.message, {
    this.statusCode,
    this.code,
  });

  final String message;
  final int? statusCode;
  final String? code;

  @override
  String toString() => message;
}

/// Low-level HTTP client wrapping the local Python filesystem REST API.
class FileExplorerApiService {
  FileExplorerApiService({
    String baseUrl = defaultBaseUrl,
    String? authToken,
    http.Client? client,
  })  : _baseUrl = _normalizeBaseUrl(baseUrl),
        _authToken = authToken,
        _client = client ?? http.Client();

  static const String defaultBaseUrl = 'http://127.0.0.1:8765';
  static const Duration _timeout = Duration(seconds: 15);
  static const int _backgroundParseThresholdBytes = 32 * 1024;

  final http.Client _client;
  String _baseUrl;
  String? _authToken;

  String get baseUrl => _baseUrl;
  String? get authToken => _authToken;

  void updateConfig({required String baseUrl, String? authToken}) {
    _baseUrl = _normalizeBaseUrl(baseUrl);
    _authToken = (authToken != null && authToken.trim().isNotEmpty)
        ? authToken.trim()
        : null;
  }

  static String _normalizeBaseUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return defaultBaseUrl;
    return trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
  }

  Uri _uri(String route, [Map<String, String>? queryParameters]) {
    final base = Uri.parse('$_baseUrl$route');
    if (queryParameters == null || queryParameters.isEmpty) {
      return base;
    }
    final filtered = <String, String>{};
    queryParameters.forEach((key, value) {
      if (value.isNotEmpty) {
        filtered[key] = value;
      }
    });
    return base.replace(queryParameters: filtered);
  }

  Map<String, String> _headers({bool hasJsonBody = false}) {
    final headers = <String, String>{
      'Accept': 'application/json',
    };
    if (hasJsonBody) {
      headers['Content-Type'] = 'application/json; charset=UTF-8';
    }
    if (_authToken != null && _authToken!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $_authToken';
    }
    return headers;
  }

  ApiException _parseError(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final message =
            decoded['error'] as String? ?? 'Request failed (${response.statusCode}).';
        final code = decoded['code'] as String?;
        return ApiException(
          message,
          statusCode: response.statusCode,
          code: code,
        );
      }
    } catch (_) {
      // Fallback to status code message when response body is not JSON.
    }
    return ApiException(
      'Request failed with status ${response.statusCode}.',
      statusCode: response.statusCode,
    );
  }

  Future<http.Response> _send(Future<http.Response> Function() request) async {
    try {
      return await request().timeout(_timeout);
    } on TimeoutException {
      throw const ApiException(
        'Connection timed out. Make sure the local backend server is running.',
        code: 'timeout',
      );
    } on http.ClientException catch (e) {
      throw ApiException(
        'Could not reach backend at $_baseUrl (${e.message}).',
        code: 'network_error',
      );
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException(
        'Could not reach backend at $_baseUrl ($e).',
        code: 'unreachable',
      );
    }
  }

  Future<BackendHealth> fetchHealth() async {
    final response = await _send(
      () => _client.get(_uri('/api/health'), headers: _headers()),
    );
    if (response.statusCode == 200) {
      final map = jsonDecode(response.body) as Map<String, dynamic>;
      return BackendHealth.fromJson(map);
    }
    throw _parseError(response);
  }

  Future<List<RootLocation>> fetchRoots() async {
    final response = await _send(
      () => _client.get(_uri('/api/roots'), headers: _headers()),
    );
    if (response.statusCode == 200) {
      final map = jsonDecode(response.body) as Map<String, dynamic>;
      final list = map['roots'] as List<dynamic>? ?? const [];
      return list
          .whereType<Map<String, dynamic>>()
          .map(RootLocation.fromJson)
          .toList(growable: false);
    }
    throw _parseError(response);
  }

  Future<DirectoryListing> listDirectory({
    String? path,
    String search = '',
    EntryFilterType filterType = EntryFilterType.all,
    String extensionFilter = '',
    bool includeHidden = false,
    SortField sortField = SortField.name,
    SortDirection sortDirection = SortDirection.asc,
    bool foldersFirst = true,
    bool recursive = false,
  }) async {
    final uri = _uri('/api/list', {
      if (path != null && path.isNotEmpty) 'path': path,
      if (search.trim().isNotEmpty) 'search': search.trim(),
      'type': filterType.apiValue,
      if (extensionFilter.trim().isNotEmpty) 'extension': extensionFilter.trim(),
      'include_hidden': includeHidden.toString(),
      'sort_by': sortField.apiValue,
      'order': sortDirection.apiValue,
      'folders_first': foldersFirst.toString(),
      'recursive': recursive.toString(),
    });

    final response = await _send(() => _client.get(uri, headers: _headers()));
    if (response.statusCode == 200) {
      if (response.bodyBytes.length > _backgroundParseThresholdBytes) {
        return compute(_parseDirectoryListing, response.body);
      }
      return _parseDirectoryListing(response.body);
    }
    throw _parseError(response);
  }

  String rawFileUrl(String path, {bool download = false}) {
    return _uri('/api/raw', {
      'path': path,
      if (download) 'download': 'true',
    }).toString();
  }

  Future<EntryDetails> fetchEntryDetails(String path) async {
    final uri = _uri('/api/info', {'path': path});
    final response = await _send(() => _client.get(uri, headers: _headers()));
    if (response.statusCode == 200) {
      final map = jsonDecode(response.body) as Map<String, dynamic>;
      return EntryDetails.fromJson(map);
    }
    throw _parseError(response);
  }

  Future<FilePreview> fetchFilePreview(String path) async {
    final uri = _uri('/api/preview', {'path': path});
    final response = await _send(() => _client.get(uri, headers: _headers()));
    if (response.statusCode == 200) {
      final map = jsonDecode(response.body) as Map<String, dynamic>;
      return FilePreview.fromJson(map);
    }
    throw _parseError(response);
  }

  Future<List<FsEntry>> copyEntries({
    required List<String> sources,
    String? destination,
  }) async {
    final response = await _send(
      () => _client.post(
        _uri('/api/copy'),
        headers: _headers(hasJsonBody: true),
        body: jsonEncode({
          'sources': sources,
          if (destination != null && destination.isNotEmpty)
            'destination': destination,
        }),
      ),
    );
    if (response.statusCode == 201) {
      final map = jsonDecode(response.body) as Map<String, dynamic>;
      final list = map['entries'] as List<dynamic>? ?? const [];
      return list
          .whereType<Map<String, dynamic>>()
          .map(FsEntry.fromJson)
          .toList(growable: false);
    }
    throw _parseError(response);
  }

  Future<DirectoryNode> fetchDirectoryTree({String? path, int depth = 2}) async {
    final uri = _uri('/api/tree', {
      if (path != null && path.isNotEmpty) 'path': path,
      'depth': depth.toString(),
    });
    final response = await _send(() => _client.get(uri, headers: _headers()));
    if (response.statusCode == 200) {
      final map = jsonDecode(response.body) as Map<String, dynamic>;
      return DirectoryNode.fromJson(map);
    }
    throw _parseError(response);
  }

  Future<FsEntry> createFolder({
    required String parentPath,
    required String name,
  }) async {
    final response = await _send(
      () => _client.post(
        _uri('/api/mkdir'),
        headers: _headers(hasJsonBody: true),
        body: jsonEncode({'parent': parentPath, 'name': name}),
      ),
    );
    if (response.statusCode == 201) {
      final map = jsonDecode(response.body) as Map<String, dynamic>;
      return FsEntry.fromJson(map['entry'] as Map<String, dynamic>);
    }
    throw _parseError(response);
  }

  Future<FsEntry> createFile({
    required String parentPath,
    required String name,
    String content = '',
  }) async {
    final response = await _send(
      () => _client.post(
        _uri('/api/file'),
        headers: _headers(hasJsonBody: true),
        body: jsonEncode({
          'parent': parentPath,
          'name': name,
          'content': content,
        }),
      ),
    );
    if (response.statusCode == 201) {
      final map = jsonDecode(response.body) as Map<String, dynamic>;
      return FsEntry.fromJson(map['entry'] as Map<String, dynamic>);
    }
    throw _parseError(response);
  }

  Future<FsEntry> renameEntry({
    required String path,
    required String newName,
  }) async {
    final response = await _send(
      () => _client.patch(
        _uri('/api/rename'),
        headers: _headers(hasJsonBody: true),
        body: jsonEncode({'path': path, 'newName': newName}),
      ),
    );
    if (response.statusCode == 200) {
      final map = jsonDecode(response.body) as Map<String, dynamic>;
      return FsEntry.fromJson(map['entry'] as Map<String, dynamic>);
    }
    throw _parseError(response);
  }

  Future<List<FsEntry>> moveEntries({
    required List<String> sources,
    required String destination,
  }) async {
    final response = await _send(
      () => _client.post(
        _uri('/api/move'),
        headers: _headers(hasJsonBody: true),
        body: jsonEncode({'sources': sources, 'destination': destination}),
      ),
    );
    if (response.statusCode == 200) {
      final map = jsonDecode(response.body) as Map<String, dynamic>;
      final list = map['entries'] as List<dynamic>? ?? const [];
      return list
          .whereType<Map<String, dynamic>>()
          .map(FsEntry.fromJson)
          .toList(growable: false);
    }
    throw _parseError(response);
  }

  Future<int> deleteEntries({
    required List<String> paths,
    bool recursive = true,
  }) async {
    final request = http.Request('DELETE', _uri('/api/delete'));
    request.headers.addAll(_headers(hasJsonBody: true));
    request.body = jsonEncode({'paths': paths, 'recursive': recursive});

    try {
      final streamed = await _client.send(request).timeout(_timeout);
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode == 200) {
        final map = jsonDecode(response.body) as Map<String, dynamic>;
        return (map['count'] as num?)?.toInt() ?? paths.length;
      }
      throw _parseError(response);
    } on TimeoutException {
      throw const ApiException(
        'Connection timed out while deleting items.',
        code: 'timeout',
      );
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException(
        'Could not reach backend at $_baseUrl ($e).',
        code: 'unreachable',
      );
    }
  }

  void dispose() {
    _client.close();
  }
}
