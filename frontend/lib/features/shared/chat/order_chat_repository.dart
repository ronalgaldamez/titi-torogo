import '../../../core/api_client.dart';

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.body,
    required this.mine,
    required this.read,
    required this.createdAt,
  });

  final int id;
  final String body;
  final bool mine;
  final bool read;
  final DateTime createdAt;

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
    id: json['id'] as int,
    body: json['body'] as String,
    mine: json['mine'] as bool,
    read: json['read'] as bool,
    createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
  );
}

class OrderChat {
  const OrderChat({
    required this.otherId,
    required this.otherName,
    required this.isOpen,
    required this.statusLabel,
    required this.messages,
  });

  final int otherId;
  final String otherName;
  final bool isOpen;
  final String statusLabel;

  /// Del más viejo al más nuevo.
  final List<ChatMessage> messages;

  factory OrderChat.fromJson(Map<String, dynamic> json) => OrderChat(
    otherId: json['other_id'] as int,
    otherName: json['other_name'] as String,
    isOpen: json['is_open'] as bool,
    statusLabel: json['status_label'] as String,
    messages: (json['messages'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(ChatMessage.fromJson)
        .toList(),
  );
}

class OrderChatRepository {
  OrderChatRepository(this._api);

  final ApiClient _api;

  /// Leer el chat también marca como leídos los mensajes de la otra persona.
  Future<OrderChat> load(int orderId) async =>
      OrderChat.fromJson(await _api.get('/orders/$orderId/messages'));

  Future<OrderChat> send(
    int orderId, {
    required String body,
    required String key,
  }) async => OrderChat.fromJson(
    await _api.post(
      '/orders/$orderId/messages',
      body: {'body': body, 'idempotency_key': key},
    ),
  );

  Future<void> report(
    int orderId, {
    required int reportedId,
    required String reason,
    required String details,
  }) => _api.post(
    '/orders/$orderId/report',
    body: {'reported_id': reportedId, 'reason': reason, 'details': details},
  );
}
