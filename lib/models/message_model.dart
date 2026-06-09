class MessageModel {
  final String id;
  final String conversationId;
  final String senderId;
  final String type; // text, audio, image, gif, location, file
  final String content; // text content or file path / url
  final int timestamp;
  String status; // sending, sent, delivered, read, failed
  final int duration; // audio duration in seconds
  final String? fileUrl;
  final String? localFilePath;
  final double? latitude;
  final double? longitude;
  final String? fileName;
  final int? fileSize;

  MessageModel({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.type,
    required this.content,
    required this.timestamp,
    this.status = 'sending',
    this.duration = 0,
    this.fileUrl,
    this.localFilePath,
    this.latitude,
    this.longitude,
    this.fileName,
    this.fileSize,
  });

  bool get isSent => status == 'sent';
  bool get isDelivered => status == 'delivered';
  bool get isRead => status == 'read';
  bool get isFailed => status == 'failed';
  bool get isSending => status == 'sending';
  bool get isAudio => type == 'audio';
  bool get isText => type == 'text';
  bool get isImage => type == 'image' || type == 'gif';
  bool get isLocation => type == 'location';
  bool get isFile => type == 'file';

  String get statusText {
    switch (status) {
      case 'sending':
        return '发送中...';
      case 'sent':
        return '已发送';
      case 'delivered':
        return '已送达';
      case 'read':
        return '已读';
      case 'failed':
        return '发送失败';
      default:
        return '';
    }
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'conversation_id': conversationId,
        'sender_id': senderId,
        'type': type,
        'content': content,
        'timestamp': timestamp,
        'status': status,
        'duration': duration,
        'file_url': fileUrl,
        'local_file_path': localFilePath,
        'latitude': latitude,
        'longitude': longitude,
        'file_name': fileName,
        'file_size': fileSize,
      };

  factory MessageModel.fromMap(Map<String, dynamic> map) => MessageModel(
        id: map['id'] ?? '',
        conversationId: map['conversation_id'] ?? '',
        senderId: map['sender_id'] ?? '',
        type: map['type'] ?? 'text',
        content: map['content'] ?? '',
        timestamp: map['timestamp'] ?? 0,
        status: map['status'] ?? 'sending',
        duration: map['duration'] ?? 0,
        fileUrl: map['file_url'],
        localFilePath: map['local_file_path'],
        latitude: map['latitude'],
        longitude: map['longitude'],
        fileName: map['file_name'],
        fileSize: map['file_size'],
      );

  MessageModel copyWith({
    String? status,
    String? fileUrl,
    String? localFilePath,
  }) =>
      MessageModel(
        id: id,
        conversationId: conversationId,
        senderId: senderId,
        type: type,
        content: content,
        timestamp: timestamp,
        status: status ?? this.status,
        duration: duration,
        fileUrl: fileUrl ?? this.fileUrl,
        localFilePath: localFilePath ?? this.localFilePath,
        latitude: latitude,
        longitude: longitude,
        fileName: fileName,
        fileSize: fileSize,
      );
}
