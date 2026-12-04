import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:gal/gal.dart';
import 'package:http/http.dart' as http;

class ApiFailure implements Exception {
  const ApiFailure(this.code, this.message, {this.status});
  final String code;
  final String message;
  final int? status;
  @override
  String toString() => message;
}

class ProcessingJob {
  const ProcessingJob({
    required this.requestId,
    required this.status,
    required this.filter,
    this.originalUrl,
    this.resultUrl,
    this.metrics,
    this.errorCode,
    this.errorMessage,
    this.createdAt,
  });

  factory ProcessingJob.fromJson(Map<String, dynamic> json) => ProcessingJob(
    requestId: json['requestId'] as String,
    status: json['status'] as String,
    filter: json['filter'] as String,
    originalUrl: json['originalUrl'] as String?,
    resultUrl: json['resultUrl'] as String?,
    metrics: (json['metrics'] as Map?)?.cast<String, dynamic>(),
    errorCode: json['errorCode'] as String?,
    errorMessage: json['errorMessage'] as String?,
    createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
  );

  final String requestId;
  final String status;
  final String filter;
  final String? originalUrl;
  final String? resultUrl;
  final Map<String, dynamic>? metrics;
  final String? errorCode;
  final String? errorMessage;
  final DateTime? createdAt;

  bool get terminal =>
      const {'succeeded', 'failed', 'rejected'}.contains(status);

  /// Estado legible para la persona; el código técnico sigue en [status].
  String get statusLabel => processingStatusLabel(status);
}

/// Métricas GPU legibles: tamaño, bloque, grid, hilos y tiempo del kernel.
/// Si no hubo lanzamiento, lo dice en vez de mostrar ceros.
List<String> gpuMetricLines(Map<String, dynamic>? metrics) {
  if (metrics == null) return const ['Métricas GPU no disponibles'];
  String dims(String prefix) => [
    'x',
    'y',
    'z',
  ].map((axis) => '${metrics['${prefix}_$axis'] ?? 1}').join('×');
  final time = (metrics['gpu_time_ms'] as num?)?.toDouble();
  return [
    '${metrics['width']}×${metrics['height']} px · bloque ${dims('block')} · grid ${dims('grid')}',
    '${metrics['threads_launched']} hilos'
        '${time == null ? '' : ' · ${time.toStringAsFixed(3)} ms de kernel GPU'}',
  ];
}

String processingStatusLabel(String status) => switch (status) {
  'accepted' => 'Recibida',
  'queued' => 'En cola de la GPU',
  'processing' => 'Ejecutando en la GPU',
  'succeeded' => 'Completada',
  'failed' => 'Fallida',
  'rejected' => 'Rechazada',
  _ => status,
};

/// Resultado de un kernel PyCUDA que no se guarda en el historial.
class FilterPreview {
  const FilterPreview({required this.png, this.gpuTimeMs, this.threads});

  final Uint8List png;
  final double? gpuTimeMs;
  final int? threads;
}

class UpsGlamApi {
  UpsGlamApi({required this.baseUrl, required this.token});

  static const _requestTimeout = Duration(seconds: 20);

  final String baseUrl;
  final String? token;

  Map<String, String> get _headers => {
    'Accept': 'application/json',
    if (token != null) 'Authorization': 'Bearer $token',
  };

  /// Vista previa en GPU con la sesión actual.
  Future<FilterPreview> preview({
    required Uint8List image,
    required String filter,
    required Map<String, dynamic> parameters,
  }) async {
    final request =
        http.MultipartRequest('POST', Uri.parse('$baseUrl/api/v1/previews'))
          ..headers.addAll(_headers)
          ..fields['filter'] = filter
          ..fields['parameters'] = jsonEncode(parameters)
          ..files.add(
            http.MultipartFile.fromBytes('file', image, filename: 'preview'),
          );
    final http.Response response;
    try {
      response = await request
          .send()
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 35));
    } on SocketException {
      throw _unreachable();
    } on http.ClientException {
      throw _unreachable();
    } on TimeoutException {
      throw const ApiFailure(
        'PROCESSING_TIMEOUT',
        'El servidor GPU tardó demasiado en responder.',
      );
    }
    if (response.statusCode >= 400) _decode(response);
    return FilterPreview(
      png: response.bodyBytes,
      gpuTimeMs: double.tryParse(response.headers['x-gpu-time-ms'] ?? ''),
      threads: int.tryParse(response.headers['x-gpu-threads'] ?? ''),
    );
  }

  /// Traduce los fallos de red a un mensaje que la persona pueda resolver.
  Future<http.Response> _network(Future<http.Response> Function() call) async {
    try {
      return await call();
    } on SocketException {
      throw _unreachable();
    } on http.ClientException {
      throw _unreachable();
    } on TimeoutException {
      throw const ApiFailure(
        'TIMEOUT',
        'El servidor tardó demasiado en responder.',
      );
    }
  }

  ApiFailure _unreachable() => ApiFailure(
    'UPSTREAM_UNAVAILABLE',
    'No hay conexión con el servidor ($baseUrl). '
        'Revisa Perfil → Configuración → Conexión con la API.',
  );

  Future<ProcessingJob> createProcessing({
    required String filePath,
    required String filter,
    required Map<String, dynamic> parameters,
  }) async {
    _requireToken();
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/api/v1/processing-requests'),
    )..headers.addAll(_headers);
    request.fields['filter'] = filter;
    request.fields['parameters'] = jsonEncode(parameters);
    request.files.add(await http.MultipartFile.fromPath('file', filePath));
    final response = await _network(
      () => request
          .send()
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 60)),
    );
    return ProcessingJob.fromJson(_decode(response));
  }

  Future<ProcessingJob> processing(String requestId) async {
    _requireToken();
    final response = await _network(
      () => http
          .get(
            Uri.parse('$baseUrl/api/v1/processing-requests/$requestId'),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 35)),
    );
    return ProcessingJob.fromJson(_decode(response));
  }

  /// Consulta el trabajo hasta un estado terminal. [onStatus] recibe cada estado
  /// intermedio (recibida, en cola, ejecutando) para mostrarlo en pantalla.
  Future<ProcessingJob> waitForResult(
    ProcessingJob initial, {
    Duration timeout = const Duration(minutes: 2),
    void Function(ProcessingJob job)? onStatus,
  }) async {
    final deadline = DateTime.now().add(timeout);
    var current = initial;
    onStatus?.call(current);
    while (!current.terminal && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(seconds: 1));
      current = await processing(current.requestId);
      onStatus?.call(current);
    }
    if (!current.terminal) {
      throw const ApiFailure(
        'PROCESSING_TIMEOUT',
        'El procesamiento superó el tiempo de espera. Consúltalo luego en el historial.',
      );
    }
    if (current.status != 'succeeded') {
      throw ApiFailure(
        current.errorCode ?? 'GPU_EXECUTION_FAILED',
        current.errorMessage ?? 'El procesamiento no pudo completarse.',
      );
    }
    return current;
  }

  /// Guarda el PNG en la galería del teléfono, en el álbum «UPSGlam».
  static Future<void> saveToGallery(Uint8List png, String name) async {
    try {
      await Gal.putImageBytes(png, album: 'UPSGlam', name: 'UPSGlam-$name');
    } on GalException catch (error) {
      throw ApiFailure('SAVE_FAILED', switch (error.type) {
        GalExceptionType.permissionDenied =>
          'Permite el acceso a Fotos para guardar el resultado.',
        GalExceptionType.notEnoughSpace =>
          'No hay espacio suficiente en el teléfono.',
        _ => 'No se pudo guardar en la galería (${error.type.code}).',
      });
    }
  }

  /// Descarga el resultado real desde su URL firmada de Supabase Storage.
  Future<Uint8List> downloadResult(ProcessingJob job) async {
    final url = job.resultUrl;
    if (url == null) {
      throw const ApiFailure(
        'RESULT_NOT_READY',
        'No existe resultado para guardar.',
      );
    }
    final response = await _network(
      () => http.get(Uri.parse(url)).timeout(_requestTimeout),
    );
    if (response.statusCode >= 400) {
      throw ApiFailure(
        'DOWNLOAD_FAILED',
        'No se pudo descargar el resultado (la URL firmada pudo vencer).',
        status: response.statusCode,
      );
    }
    return response.bodyBytes;
  }

  /// Descarga el resultado persistido y lo guarda en la galería.
  Future<void> saveResult(ProcessingJob job) async =>
      saveToGallery(await downloadResult(job), job.requestId);

  Future<List<Map<String, dynamic>>> communities({String? search}) async {
    final suffix = search == null || search.trim().isEmpty
        ? ''
        : '?search=${Uri.encodeQueryComponent(search.trim())}';
    return _getList('/api/v1/communities$suffix');
  }

  Future<List<Map<String, dynamic>>> feed() => _getList('/api/v1/feed');

  Future<List<Map<String, dynamic>>> communityPosts(String communityId) =>
      _getList('/api/v1/communities/$communityId/posts');

  Future<void> joinCommunity(String communityId) async {
    await _send('POST', '/api/v1/communities/$communityId/memberships');
  }

  Future<void> leaveCommunity(String communityId) async {
    await _send('DELETE', '/api/v1/communities/$communityId/memberships/me');
  }

  Future<Map<String, dynamic>> community(String communityId) =>
      _get('/api/v1/communities/$communityId');

  Future<Map<String, dynamic>> createCommunity({
    required String name,
    required String description,
    required String category,
    required String visibility,
  }) => _sendForJson(
    'POST',
    '/api/v1/communities',
    body: {
      'name': name,
      'description': description,
      'category': category,
      'visibility': visibility,
    },
  );

  Future<Map<String, dynamic>> updateCommunity(
    String communityId, {
    required String name,
    required String description,
    required String category,
    required String visibility,
  }) => _sendForJson(
    'PATCH',
    '/api/v1/communities/$communityId',
    body: {
      'name': name,
      'description': description,
      'category': category,
      'visibility': visibility,
    },
  );

  Future<void> deleteCommunity(String communityId) =>
      _send('DELETE', '/api/v1/communities/$communityId');

  Future<List<Map<String, dynamic>>> members(String communityId) =>
      _getList('/api/v1/communities/$communityId/members');

  /// Envía una invitación; la persona decide si entra.
  Future<void> inviteMember(String communityId, String userId) => _send(
    'POST',
    '/api/v1/communities/$communityId/members',
    body: {'userId': userId},
  );

  Future<void> setMemberRole(String communityId, String userId, String role) =>
      _send(
        'PATCH',
        '/api/v1/communities/$communityId/members/$userId',
        body: {'role': role},
      );

  Future<void> removeMember(String communityId, String userId) =>
      _send('DELETE', '/api/v1/communities/$communityId/members/$userId');

  Future<List<Map<String, dynamic>>> searchUsers(String search) => _getList(
    '/api/v1/users?search=${Uri.encodeQueryComponent(search.trim())}',
  );

  Future<Map<String, dynamic>> user(String userId) =>
      _get('/api/v1/users/$userId');

  Future<List<Map<String, dynamic>>> userPosts(String userId) =>
      _getList('/api/v1/users/$userId/posts');

  Future<Map<String, dynamic>> userStats(String userId) =>
      _get('/api/v1/users/$userId/stats');

  Future<void> follow(String userId) =>
      _send('POST', '/api/v1/users/$userId/follow');

  Future<void> unfollow(String userId) =>
      _send('DELETE', '/api/v1/users/$userId/follow');

  Future<List<Map<String, dynamic>>> invitations() =>
      _getList('/api/v1/invitations');

  Future<void> acceptInvitation(String communityId) =>
      _send('POST', '/api/v1/invitations/$communityId/accept');

  Future<void> rejectInvitation(String communityId) =>
      _send('DELETE', '/api/v1/invitations/$communityId');

  Future<Map<String, dynamic>> setAvatar(String filePath) =>
      _upload('/api/v1/me/avatar', filePath);

  Future<Map<String, dynamic>> removeAvatar() =>
      _sendForJson('DELETE', '/api/v1/me/avatar');

  /// [kind] es `avatar` o `cover`.
  Future<Map<String, dynamic>> setCommunityPhoto(
    String communityId,
    String kind,
    String filePath,
  ) => _upload('/api/v1/communities/$communityId/$kind', filePath);

  Future<Map<String, dynamic>> removeCommunityPhoto(
    String communityId,
    String kind,
  ) => _sendForJson('DELETE', '/api/v1/communities/$communityId/$kind');

  Future<Map<String, dynamic>> _upload(String path, String filePath) async {
    _requireToken();
    final request = http.MultipartRequest('POST', Uri.parse('$baseUrl$path'))
      ..headers.addAll(_headers)
      ..files.add(await http.MultipartFile.fromPath('file', filePath));
    final response = await _network(
      () => request
          .send()
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 60)),
    );
    return _decode(response);
  }

  Future<List<Map<String, dynamic>>> notifications() =>
      _getList('/api/v1/notifications');

  Future<void> readNotifications() =>
      _send('POST', '/api/v1/notifications/read');

  Future<void> readNotification(String id) =>
      _send('POST', '/api/v1/notifications/$id/read');

  Future<void> clearNotifications() => _send('DELETE', '/api/v1/notifications');

  Future<void> deleteNotification(String id) =>
      _send('DELETE', '/api/v1/notifications/$id');

  Future<List<Map<String, dynamic>>> conversations() =>
      _getList('/api/v1/conversations');

  Future<void> readConversations() =>
      _send('POST', '/api/v1/conversations/read');

  Future<void> readConversation(String communityId) =>
      _send('POST', '/api/v1/conversations/$communityId/read');

  Future<void> clearConversations() => _send('DELETE', '/api/v1/conversations');

  Future<void> clearConversation(String communityId) =>
      _send('DELETE', '/api/v1/conversations/$communityId');

  Future<List<Map<String, dynamic>>> messages(String communityId) =>
      _getList('/api/v1/communities/$communityId/messages');

  Future<void> sendMessage(String communityId, String body) => _send(
    'POST',
    '/api/v1/communities/$communityId/messages',
    body: {'body': body},
  );

  Future<Map<String, dynamic>> me() => _get('/api/v1/me');

  Future<Map<String, dynamic>> updateMe({
    required String displayName,
    required String username,
    required String bio,
  }) async {
    _requireToken();
    final response = await _network(
      () => http
          .patch(
            Uri.parse('$baseUrl/api/v1/me'),
            headers: {..._headers, 'Content-Type': 'application/json'},
            body: jsonEncode({
              'displayName': displayName,
              'username': username,
              'bio': bio,
            }),
          )
          .timeout(_requestTimeout),
    );
    return _decode(response);
  }

  Future<List<Map<String, dynamic>>> history() =>
      _getList('/api/v1/processing-requests');

  Future<ProcessingJob> retryProcessing(String requestId) async {
    final response = await _sendForJson(
      'POST',
      '/api/v1/processing-requests/$requestId/retry',
    );
    return ProcessingJob.fromJson(response);
  }

  Future<void> like(String postId) async {
    await _send('POST', '/api/v1/posts/$postId/likes');
  }

  Future<void> unlike(String postId) async {
    await _send('DELETE', '/api/v1/posts/$postId/likes/me');
  }

  Future<List<Map<String, dynamic>>> comments(String postId) =>
      _getList('/api/v1/posts/$postId/comments');

  Future<void> comment(String postId, String body) async {
    await _send('POST', '/api/v1/posts/$postId/comments', body: {'body': body});
  }

  Future<void> createPost({
    required String communityId,
    required String processingRequestId,
    required String caption,
  }) async {
    await _send(
      'POST',
      '/api/v1/posts',
      body: {
        'communityId': communityId,
        'processingRequestId': processingRequestId,
        'caption': caption,
      },
    );
  }

  Future<void> updatePost(String postId, String caption) async {
    await _send('PATCH', '/api/v1/posts/$postId', body: {'caption': caption});
  }

  Future<void> deletePost(String postId) async {
    await _send('DELETE', '/api/v1/posts/$postId');
  }

  Future<Map<String, dynamic>> _get(String path) async {
    _requireToken();
    final response = await _network(
      () => http
          .get(Uri.parse('$baseUrl$path'), headers: _headers)
          .timeout(_requestTimeout),
    );
    return _decode(response);
  }

  Future<List<Map<String, dynamic>>> _getList(String path) async {
    _requireToken();
    final response = await _network(
      () => http
          .get(Uri.parse('$baseUrl$path'), headers: _headers)
          .timeout(_requestTimeout),
    );
    if (response.statusCode >= 400) {
      _decode(response);
    }
    return (jsonDecode(response.body) as List)
        .map((item) => (item as Map).cast<String, dynamic>())
        .toList();
  }

  Future<void> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    _requireToken();
    final request = http.Request(method, Uri.parse('$baseUrl$path'))
      ..headers.addAll({
        ..._headers,
        if (body != null) 'Content-Type': 'application/json',
      });
    if (body != null) request.body = jsonEncode(body);
    final response = await _network(
      () => request
          .send()
          .then(http.Response.fromStream)
          .timeout(_requestTimeout),
    );
    if (response.statusCode >= 400) _decode(response);
  }

  Future<Map<String, dynamic>> _sendForJson(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    _requireToken();
    final request = http.Request(method, Uri.parse('$baseUrl$path'))
      ..headers.addAll({
        ..._headers,
        if (body != null) 'Content-Type': 'application/json',
      });
    if (body != null) request.body = jsonEncode(body);
    final response = await _network(
      () => request
          .send()
          .then(http.Response.fromStream)
          .timeout(_requestTimeout),
    );
    return _decode(response);
  }

  Map<String, dynamic> _decode(http.Response response) {
    final body = _jsonObject(response.body);
    if (response.statusCode >= 400) {
      throw ApiFailure(
        body['code'] as String? ?? 'HTTP_ERROR',
        body['message'] as String? ?? 'La API devolvió un error.',
        status: response.statusCode,
      );
    }
    return body;
  }

  /// Un proxy puede responder HTML; eso no debe ocultar el código HTTP real.
  Map<String, dynamic> _jsonObject(String raw) {
    if (raw.isEmpty) return {};
    try {
      final value = jsonDecode(raw);
      return value is Map ? value.cast<String, dynamic>() : {};
    } on FormatException {
      return {};
    }
  }

  void _requireToken() {
    if (token == null || token!.isEmpty) {
      throw const ApiFailure(
        'AUTH_REQUIRED',
        'Inicia sesión antes de usar la API.',
      );
    }
  }
}
