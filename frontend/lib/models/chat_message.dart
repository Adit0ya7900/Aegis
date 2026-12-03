class ChatMessage {
  final String id;
  final String requestId;
  final String senderId;
  final String senderName;
  final String senderRole;
  final String messageText;
  final String messageType;
  final DateTime createdAt;

  const ChatMessage({
    required this.id,
    required this.requestId,
    required this.senderId,
    required this.senderName,
    required this.senderRole,
    required this.messageText,
    required this.messageType,
    required this.createdAt,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: json['id']?.toString() ?? '',
      requestId: json['request_id']?.toString() ?? '',
      senderId: json['sender_id']?.toString() ?? '',
      senderName: json['sender_name']?.toString() ?? 'Member',
      senderRole: json['sender_role']?.toString() ?? 'community_member',
      messageText: json['message_text']?.toString() ?? '',
      messageType: json['message_type']?.toString() ?? 'text',
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}
