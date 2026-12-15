class Conversation {
  final int id;
  final int? companyId;
  final String companyName;
  final int? enduserId;
  final String enduserName;
  final String? lastMessage;
  final String? lastMessageSender;
  final DateTime? updatedAt;
  final bool isRead;
  final bool hasUnread;
  final bool hasAudio;

  const Conversation({
    required this.id,
    this.companyId,
    this.companyName = '',
    this.enduserId,
    this.enduserName = '',
    this.lastMessage,
    this.lastMessageSender,
    this.updatedAt,
    this.isRead = true,
    this.hasUnread = false,
    this.hasAudio = false,
  });

  factory Conversation.fromJson(Map<String, dynamic> json) {
    return Conversation(
      id: json['conversation_id'] ?? json['id'] ?? 0,
      companyId: json['company_id'],
      companyName: json['company_name'] ?? '',
      enduserId: json['enduser_id'],
      enduserName: json['enduser_name'] ?? '',
      lastMessage: json['last_message'],
      lastMessageSender: json['last_message_sender'],
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
      isRead: json['is_read'] ?? true,
      hasUnread: json['has_unread'] ?? false,
      hasAudio: json['has_audio'] ?? false,
    );
  }
}
