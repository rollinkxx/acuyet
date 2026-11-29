import 'dart:convert';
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
  final String? conversationUrl;
  final String? sessionKey;
  ConvInfo(this.executionStatus, this.sandboxStatus, this.conversationUrl,
      this.sessionKey);

  factory ConvInfo.fromJson(Map<String, dynamic> j) => ConvInfo(
        (j['execution_status'] ?? '').toString(),
        (j['sandbox_status'] ?? '').toString(),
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
    receiveTimeout: const Duration(seconds: 30),
  ));
  final Dio _raw = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 20),
    receiveTimeout: const Duration(seconds: 30),
  ));

  Options get _opts => Options(headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      });

  Future<void> verify() async {
    await _dio.get('/api/v1/users/me', options: _opts);
  }

  Future<List<Conversation>> conversations() async {
    final r = await _dio.get('/api/v1/app-conversations/search',
        queryParameters: {'limit': 50}, options: _opts);
    final list = (r.data['items'] as List?) ?? [];
    return list
        .whereType<Map>()
        .map((e) => Conversation.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Returns the start-task id or conversation id (resolve with [resolveStartTask]).
  Future<String> createConversation(String message, {String? repo}) async {
    final r = await _dio.post('/api/v1/app-conversations',
        data: {
          'initial_message': {
            'content': [
              {'type': 'text', 'text': message}
            ]
          },
          if (repo != null && repo.isNotEmpty) 'selected_repository': repo,
        },
        options: _opts);
    final d = r.data as Map;
    return (d['app_conversation_id'] ?? d['id']).toString();
  }

  /// Returns conversation id when ready, null while starting.
  /// If [id] is already a conversation (not a start task), returns [id].
  Future<String?> resolveStartTask(String id) async {
    final r = await _dio.get('/api/v1/app-conversations/start-tasks',
        queryParameters: {'ids': id}, options: _opts);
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
        queryParameters: {'ids': id}, options: _opts);
    final list = (r.data as List?) ?? [];
    if (list.isEmpty || list.first is! Map) return null;
    return ConvInfo.fromJson(Map<String, dynamic>.from(list.first));
  }

  Future<List<Map<String, dynamic>>> events(String id) async {
    final r = await _dio.get('/api/v1/conversation/$id/events/search',
        queryParameters: {'limit': 100}, options: _opts);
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

  Future<void> sendMessage(String id, ConvInfo info, String text) async {
    final url = info.conversationUrl ?? '';
    final idx = url.indexOf('/api/conversations');
    final base = idx >= 0 ? url.substring(0, idx) : url;
    await _raw.post('$base/api/conversations/$id/events',
        data: jsonEncode({
          'role': 'user',
          'content': [
            {'type': 'text', 'text': text}
          ],
          'run': true,
        }),
        options: Options(headers: {
          'X-Session-API-Key': info.sessionKey ?? '',
          'Content-Type': 'application/json',
        }));
  }

  Future<void> deleteConversation(String id) async {
    await _dio.delete('/api/v1/app-conversations/$id', options: _opts);
  }
}
