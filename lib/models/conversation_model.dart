import 'message_model.dart';

class ConversationModel {
  final String id;
  final String peerId;
  final String peerName;
  final String? peerAvatar;
  final bool isStarred;
  final bool isSystemSession;
  final bool isNotes;
  final MessageModel? lastMessage;
  final int lastMessageTime;
  final int unreadCount;

  ConversationModel({
    required this.id,
    required this.peerId,
    required this.peerName,
    this.peerAvatar,
    this.isStarred = false,
    this.isSystemSession = false,
    this.isNotes = false,
    this.lastMessage,
    this.lastMessageTime = 0,
    this.unreadCount = 0,
  });

  String get lastMessagePreview {
    if (lastMessage == null) return '';
    switch (lastMessage!.type) {
      case 'audio':
        return '🎤 音频消息';
      case 'image':
        return '📷 图片';
      case 'gif':
        return '🎭 GIF';
      case 'location':
        return '📍 位置';
      case 'file':
        return '📎 ${lastMessage!.fileName ?? '文件'}';
      default:
        return lastMessage!.content;
    }
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'peer_id': peerId,
        'peer_name': peerName,
        'peer_avatar': peerAvatar,
        'is_starred': isStarred ? 1 : 0,
        'is_system': isSystemSession ? 1 : 0,
        'is_notes': isNotes ? 1 : 0,
        'last_message_time': lastMessageTime,
        'unread_count': unreadCount,
      };

  factory ConversationModel.fromMap(Map<String, dynamic> map) =>
      ConversationModel(
        id: map['id'] ?? '',
        peerId: map['peer_id'] ?? '',
        peerName: map['peer_name'] ?? '',
        peerAvatar: map['peer_avatar'],
        isStarred: (map['is_starred'] ?? 0) == 1,
        isSystemSession: (map['is_system'] ?? 0) == 1,
        isNotes: (map['is_notes'] ?? 0) == 1,
        lastMessageTime: map['last_message_time'] ?? 0,
        unreadCount: map['unread_count'] ?? 0,
      );

  ConversationModel copyWith({
    String? id,
    String? peerId,
    String? peerName,
    String? peerAvatar,
    bool? isStarred,
    bool? isSystemSession,
    bool? isNotes,
    MessageModel? lastMessage,
    int? lastMessageTime,
    int? unreadCount,
  }) =>
      ConversationModel(
        id: id ?? this.id,
        peerId: peerId ?? this.peerId,
        peerName: peerName ?? this.peerName,
        peerAvatar: peerAvatar ?? this.peerAvatar,
        isStarred: isStarred ?? this.isStarred,
        isSystemSession: isSystemSession ?? this.isSystemSession,
        isNotes: isNotes ?? this.isNotes,
        lastMessage: lastMessage ?? this.lastMessage,
        lastMessageTime: lastMessageTime ?? this.lastMessageTime,
        unreadCount: unreadCount ?? this.unreadCount,
      );
}
