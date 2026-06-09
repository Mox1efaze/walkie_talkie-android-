class UserModel {
  final String id;
  final String nickname;
  final String? remark;
  final String? avatarUrl;
  final bool isOnline;
  final bool isStarred;
  final bool isSystemAccount;

  UserModel({
    required this.id,
    required this.nickname,
    this.remark,
    this.avatarUrl,
    this.isOnline = false,
    this.isStarred = false,
    this.isSystemAccount = false,
  });

  String get displayName => remark ?? nickname;

  Map<String, dynamic> toMap() => {
        'id': id,
        'nickname': nickname,
        'remark': remark,
        'avatar_url': avatarUrl,
        'is_online': isOnline ? 1 : 0,
        'is_starred': isStarred ? 1 : 0,
        'is_system': isSystemAccount ? 1 : 0,
      };

  factory UserModel.fromMap(Map<String, dynamic> map) => UserModel(
        id: map['id'],
        nickname: map['nickname'] ?? '',
        remark: map['remark'],
        avatarUrl: map['avatar_url'],
        isOnline: (map['is_online'] ?? 0) == 1,
        isStarred: (map['is_starred'] ?? 0) == 1,
        isSystemAccount: (map['is_system'] ?? 0) == 1,
      );

  UserModel copyWith({
    String? id,
    String? nickname,
    String? remark,
    String? avatarUrl,
    bool? isOnline,
    bool? isStarred,
    bool? isSystemAccount,
  }) =>
      UserModel(
        id: id ?? this.id,
        nickname: nickname ?? this.nickname,
        remark: remark ?? this.remark,
        avatarUrl: avatarUrl ?? this.avatarUrl,
        isOnline: isOnline ?? this.isOnline,
        isStarred: isStarred ?? this.isStarred,
        isSystemAccount: isSystemAccount ?? this.isSystemAccount,
      );
}
