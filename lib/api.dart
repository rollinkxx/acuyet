import 'package:dio/dio.dart';

class Conversation {
  final String id;
  final String title;
  final String status;
  final String? repo;
  final DateTime? updated;
  Conversation(this.id, this.title, this.status, this.repo, this.updated);

  factory Conversation.fromJson(Map<String, dynamic> j) => Conversation(
        (j['id'] ?? '').toString(),
        ((j['title'] ?? '').toString().isEmpty
                ? 'Untitled'
                : j['title'])
            .toString(),
        (j['execution_status'] ?? j['sandbox_status'] ?? '').toString(),
        j['selected_repository']?.toString(),
        DateTime.tryParse((j['updated_at'] ?? '').toString()),
      );
}

class ConvInfo {
  final String executionStatus;
  final String sandboxStatus;
  final String? sandboxId;
  final String? conversationUrl;
  final String? sessionKey;
  ConvInfo(this.executionStatus, this.sandboxStatus, this.sandboxId,
      this.conversationUrl, this.sessionKey);

  factory ConvInfo.fromJson(Map<String, dynamic> j) => ConvInfo(
        (j['execution_status'] ?? '').toString(),
        (j['sandbox_status'] ?? '').toString(),
        j['sandbox_id']?.toString(),
        j['conversation_url']?.toString(),
        j['session_api_key']?.toString(),
      );
}

class Api {
  static const baseUrl = 'https://app.all-hands.dev';
  String? token;
  final Dio _dio = Dio(BaseOptions(
    baseUrl: baseUrl,
    connectTimeout: const Duration(seconds: 20),
    receiveTimeout: const Duration(seconds: 45),
  ));
  final Dio _raw = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 20),
    receiveTimeout: const Duration(seconds: 30),
  ));

  Options _opts({Map<String, String>? extra}) => Options(headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        ...?extra,
      });

  // 1. Profile / auth
  Future<void> verify() async {
    await _dio.get('/api/v1/users/me', options: _opts());
  }

  // 2. Conversations
  Future<List<Conversation>> conversations({String? query}) async {
    final r = await _dio.get('/api/v1/app-conversations/search',
        queryParameters: {
          'limit': 50,
          if (query != null && query.isNotEmpty) 'title__contains': query,
        },
        options: _opts());
    final list = (r.data['items'] as List?) ?? [];
    return list
        .whereType<Map>()
        .map((e) => Conversation.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  // 3. Create conversation. Returns start-task id or conversation id.
  Future<String> createConversation(String message,
      {String? repo,
      String? branch,
      String? title,
      String? model,
      bool planMode = false}) async {
    final r = await _dio.post('/api/v1/app-conversations',
        data: {
          'initial_message': {
            'role': 'user',
            'content': [
              {'type': 'text', 'text': message}
            ],
            'run': true,
          },
          if (title != null && title.isNotEmpty) 'title': title,
          if (repo != null && repo.isNotEmpty) ...{
            'selected_repository': repo,
            'git_provider': 'github',
          },
          if (branch != null && branch.isNotEmpty) 'selected_branch': branch,
          if (model != null && model.isNotEmpty) 'llm_model': model,
          if (planMode) 'agent_type': 'plan',
          'tags': {'source': 'acuyet-android'},
        },
        options: _opts());
    final d = r.data as Map;
    return (d['app_conversation_id'] ?? d['id']).toString();
  }

  /// Returns conversation id when ready, null while starting.
  Future<String?> resolveStartTask(String id) async {
    final r = await _dio.get('/api/v1/app-conversations/start-tasks',
        queryParameters: {'ids': id}, options: _opts());
    final list = (r.data as List?) ?? [];
    final item = list.isEmpty ? null : list.first;
    if (item is! Map) return id;
    final status = (item['status'] ?? '').toString();
    if (status == 'ERROR') {
      throw Exception((item['detail'] ?? 'Gagal memulai percakapan').toString());
    }
    final convId = item['app_conversation_id'];
    if (status == 'READY' && convId != null) return convId.toString();
    return null;
  }

  Future<ConvInfo?> info(String id) async {
    final r = await _dio.get('/api/v1/app-conversations',
        queryParameters: {'ids': id}, options: _opts());
    final list = (r.data as List?) ?? [];
    if (list.isEmpty || list.first is! Map) return null;
    return ConvInfo.fromJson(Map<String, dynamic>.from(list.first));
  }

  // 4. Events (newest 30, returned oldest-first). Events can be very large.
  Future<List<Map<String, dynamic>>> events(String id) async {
    final r = await _dio.get('/api/v1/conversation/$id/events/search',
        queryParameters: {'limit': 30, 'sort_order': 'TIMESTAMP_DESC'},
        options: _opts());
    final list = (r.data['items'] as List?) ?? [];
    final out = list
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    out.sort((a, b) => (a['timestamp'] ?? '')
        .toString()
        .compareTo((b['timestamp'] ?? '').toString()));
    return out;
  }

  // 5. Send message (app server)
  Future<void> sendMessage(String id, ConvInfo? info, String text) async {
    await _dio.post('/api/v1/app-conversations/$id/send-message',
        data: {
          'role': 'user',
          'content': [
            {'type': 'text', 'text': text}
          ],
          'run': true,
        },
        options: _opts(extra: {
          'Content-Type': 'application/json',
          'Idempotency-Key':
              '${DateTime.now().microsecondsSinceEpoch}-${text.hashCode}',
        }));
  }

  // 6. Runtime action: pause | run | interrupt
  Future<void> runtimeAction(ConvInfo info, String action) async {
    final url = (info.conversationUrl ?? '').replaceAll(RegExp(r'/+$'), '');
    await _raw.post('$url/$action',
        data: {},
        options: Options(headers: {
          'X-Session-API-Key': info.sessionKey ?? '',
          'Content-Type': 'application/json',
        }));
  }

  // 7. Sandbox
  Future<void> sandboxAction(String sandboxId, String action) async {
    await _dio.post('/api/v1/sandboxes/$sandboxId/$action', options: _opts());
  }

  // 8. Workspace files
  Future<List<dynamic>> files(String id) async {
    final r = await _dio.get('/api/v1/app-conversations/$id/files',
        options: _opts());
    final d = r.data;
    return d is List ? d : ((d['items'] as List?) ?? []);
  }

  Future<String> fileContent(String id, String path) async {
    final r = await _dio.get('/api/v1/app-conversations/$id/file',
        queryParameters: {'file_path': path},
        options: _opts().copyWith(responseType: ResponseType.plain));
    return r.data.toString();
  }

  // 9. Models
  Future<List<String>> models() async {
    final r = await _dio.get('/api/v1/config/models/search',
        queryParameters: {'limit': 100, 'verified__eq': true},
        options: _opts());
    final list = (r.data['items'] as List?) ?? [];
    return list
        .map((e) => e is Map ? (e['name'] ?? e['id'] ?? '').toString() : '$e')
        .where((s) => s.isNotEmpty)
        .toList();
  }

  // 10. Repositories & branches
  Future<List<String>> repositories(String query) async {
    final r = await _dio.get('/api/v1/git/repositories/search',
        queryParameters: {'provider': 'github', 'query': query, 'limit': 20},
        options: _opts());
    final list = (r.data['items'] as List?) ?? [];
    return list
        .map((e) => e is Map
            ? (e['full_name'] ?? e['name'] ?? '').toString()
            : '$e')
        .where((s) => s.isNotEmpty)
        .toList();
  }

  Future<List<String>> branches(String repo, String query) async {
    final r = await _dio.get('/api/v1/git/branches/search',
        queryParameters: {
          'provider': 'github',
          'repository': repo,
          'query': query,
          'limit': 50
        },
        options: _opts());
    final list = (r.data['items'] as List?) ?? [];
    return list
        .map((e) => e is Map ? (e['name'] ?? '').toString() : '$e')
        .where((s) => s.isNotEmpty)
        .toList();
  }

  // 11. Update / delete
  Future<void> renameConversation(String id, String title) async {
    await _dio.patch('/api/v1/app-conversations/$id',
        data: {'title': title}, options: _opts());
  }

  Future<void> deleteConversation(String id) async {
    await _dio.delete('/api/v1/app-conversations/$id', options: _opts());
  }
}
