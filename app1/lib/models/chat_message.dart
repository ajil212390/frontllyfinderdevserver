class ChatMessage {
  final int id;
  final String senderType;
  final String? textContent;
  final String? audioUrl;
  final int? duration;
  final String? waveform;
  final bool isRead;
  final DateTime? timestamp;
  final String orderStatus;

  final String? imageUrl;
  final String? localFilePath;
  final String? localAudioPath;
  final String status; // 'sending', 'sent', 'failed'

  const ChatMessage({
    required this.id,
    required this.senderType,
    this.textContent,
    this.audioUrl,
    this.imageUrl,
    this.localFilePath,
    this.localAudioPath,
    this.duration,
    this.waveform,
    this.isRead = false,
    this.timestamp,
    this.orderStatus = 'pending',
    this.status = 'sent',
  });

  bool get isOrderMessage {
    if (textContent == null) return false;
    final t = textContent!;
    return t.startsWith('🛍️ New Order') ||
        t.startsWith('🛒 New Order') ||
        t.startsWith('🛍 New Order') ||
        (t.contains('New Order') && !t.contains('Order Bill') && !t.contains('🧾'));
  }

  bool get hasAudio =>
      (audioUrl != null && audioUrl!.isNotEmpty) ||
      (localAudioPath != null && localAudioPath!.isNotEmpty);

  bool get hasImage =>
      (imageUrl != null && imageUrl!.isNotEmpty) ||
      (localFilePath != null && localFilePath!.isNotEmpty);

  bool get isSending => status == 'sending';
  bool get isFailed => status == 'failed';
  bool get isSent => status == 'sent';

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: json['id'] ?? 0,
      senderType: json['sender_type'] ?? '',
      textContent: json['text_content'],
      audioUrl: json['audio_url'],
      imageUrl: json['image_url'] ?? json['image'],
      duration: json['duration'],
      waveform: json['waveform'],
      isRead: json['is_read'] ?? false,
      timestamp: json['timestamp'] != null
          ? DateTime.tryParse(json['timestamp'].toString())
          : null,
      orderStatus: json['order_status'] ?? 'pending',
      status: 'sent',
    );
  }

  ChatMessage copyWith({
    int? id,
    String? senderType,
    String? textContent,
    String? audioUrl,
    String? imageUrl,
    String? localFilePath,
    String? localAudioPath,
    int? duration,
    String? waveform,
    bool? isRead,
    DateTime? timestamp,
    String? orderStatus,
    String? status,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      senderType: senderType ?? this.senderType,
      textContent: textContent ?? this.textContent,
      audioUrl: audioUrl ?? this.audioUrl,
      imageUrl: imageUrl ?? this.imageUrl,
      localFilePath: localFilePath ?? this.localFilePath,
      localAudioPath: localAudioPath ?? this.localAudioPath,
      duration: duration ?? this.duration,
      waveform: waveform ?? this.waveform,
      isRead: isRead ?? this.isRead,
      timestamp: timestamp ?? this.timestamp,
      orderStatus: orderStatus ?? this.orderStatus,
      status: status ?? this.status,
    );
  }
}
