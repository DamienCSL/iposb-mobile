import '../../../../core/network/driver_api_client.dart';

class ChatApiDataSource {
  ChatApiDataSource(this._api);

  final DriverApiClient _api;

  Future<List<Map<String, dynamic>>> listFaq() async {
    final json = await _api.getJson('/chat/help/faq');
    final list = json['faq'];
    if (list is! List) return const [];
    return list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<Map<String, dynamic>> openThread({
    required String cnNo,
    required String threadType,
  }) async {
    final json = await _api.postJson(
      '/chat/orders/${Uri.encodeComponent(cnNo)}/open',
      body: {'threadType': threadType},
    );
    final thread = json['thread'];
    if (thread is Map<String, dynamic>) return thread;
    if (thread is Map) return Map<String, dynamic>.from(thread);
    throw Exception('Missing thread in response');
  }

  Future<List<Map<String, dynamic>>> listMessages(
    int threadId, {
    int afterId = 0,
  }) async {
    final json = await _api.getJson(
      '/chat/threads/$threadId/messages',
      query: afterId > 0 ? {'after': '$afterId'} : null,
    );
    final list = json['messages'];
    if (list is! List) return const [];
    return list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<Map<String, dynamic>> sendMessage({
    required int threadId,
    required String body,
  }) async {
    final json = await _api.postJson(
      '/chat/threads/$threadId/messages',
      body: {'body': body},
    );
    return Map<String, dynamic>.from(json);
  }

  Future<void> escalate(int threadId) async {
    await _api.postJson('/chat/threads/$threadId/escalate');
  }

  Future<Map<String, dynamic>> listCategories() async {
    final json = await _api.getJson('/chat/help/categories');
    return Map<String, dynamic>.from(json);
  }

  Future<Map<String, dynamic>> submitTicket({
    required String cnNo,
    required String issue,
    required String category,
    required String problemType,
    String? callbackName,
    String? callbackPhone,
  }) async {
    final json = await _api.postJson(
      '/chat/tickets',
      body: {
        'cnNo': cnNo,
        'issue': issue,
        'category': category,
        'problemType': problemType,
        if (callbackName != null && callbackName.isNotEmpty)
          'callbackName': callbackName,
        if (callbackPhone != null && callbackPhone.isNotEmpty)
          'callbackPhone': callbackPhone,
      },
    );
    return Map<String, dynamic>.from(json);
  }

  Future<Map<String, dynamic>> helpAsk({
    required String cnNo,
    String? questionId,
    String? message,
  }) async {
    final json = await _api.postJson(
      '/chat/help/ask',
      body: {
        'cnNo': cnNo,
        if (questionId != null) 'questionId': questionId,
        if (message != null) 'message': message,
      },
    );
    return Map<String, dynamic>.from(json);
  }
}
