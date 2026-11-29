import 'package:dio/dio.dart';

class Conversation {
  final String id;
  final String title;
  final String status;
  final String? repo;
  final DateTime? updated;
  Conversation(this.id, this.title, this.status, this.repo, this.updated);

  factory Conversation.fromJson(Map<String, dynamic> j) => Conversation(
        j['conversation_id']?.toString() ?? '',
        (j['title'] ?? 'Untitled').toString(),
        (j['status'] ?? '').toString(),
        j['selected_repository']?.toString(),
        DateTime.tryParse((j['last_updated_at'] ?? '').toString()),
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

  Options get _opts => Options(headers: {
        'Authorization': 'Bearer $token',
        'X-Session-API-Key': token,
      });

  Future<void> verify() async {
    await _dio.get('/api/conversations',
        queryParameters: {'limit': 1}, options: _opts);
  }

  Future<List<Conversation>> conversations() async {
    final r = await _dio.get('/api/conversations',
        queryParameters: {'limit': 50}, options: _opts);
    final list = (r.data['results'] as List?) ?? [];
    return list
        .map((e) => Conversation.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<String> createConversation(String message, {String? repo}) async {
    final r = await _dio.post('/api/conversations',
        data: {
          'initial_user_msg': message,
          if (repo != null && repo.isNotEmpty) 'repository': repo,
        },
        options: _opts);
    return r.data['conversation_id'].toString();
  }

  Future<void> deleteConversation(String id) async {
    await _dio.delete('/api/conversations/$id', options: _opts);
  }

  Future<List<Map<String, dynamic>>> events(String id) async {
    final r = await _dio.get('/api/conversations/$id/events',
        queryParameters: {'start_id': 0, 'limit': 100}, options: _opts);
    final list = (r.data['events'] as List?) ?? [];
    return list.map((e) => Map<String, dynamic>.from(e)).toList();
  }
}
