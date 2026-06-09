import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/chat_provider.dart';
import '../widgets/network_banner.dart';
import '../widgets/conversation_tile.dart';
import '../models/conversation_model.dart';
import '../services/auth_service.dart';
import '../utils/constants.dart';
import 'chat_detail_screen.dart';
import 'login_screen.dart';

class ConversationListScreen extends StatefulWidget {
  final String userId;
  final String username;
  final String nickname;

  const ConversationListScreen({
    super.key,
    required this.userId,
    required this.username,
    required this.nickname,
  });

  @override
  State<ConversationListScreen> createState() =>
      _ConversationListScreenState();
}

class _ConversationListScreenState extends State<ConversationListScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ChatProvider>().initialize(
        widget.userId,
        nickname: widget.nickname,
      );
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onConversationTap(ConversationModel conv) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatDetailScreen(conversation: conv),
      ),
    );
  }

  void _onConversationLongPress(ConversationModel conv) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(
                  conv.isStarred ? Icons.star : Icons.star_border,
                  color: AppColors.starYellow,
                ),
                title:
                    Text(conv.isStarred ? '取消星标' : '置顶收藏'),
                onTap: () {
                  context
                      .read<ChatProvider>()
                      .toggleStarConversation(conv.id);
                  Navigator.pop(ctx);
                },
              ),
              if (!conv.isNotes && !conv.id.startsWith('notes_')) ...[
                ListTile(
                  leading: const Icon(Icons.notifications_off,
                      color: AppColors.textSecondary),
                  title: const Text('消息通知'),
                  onTap: () => Navigator.pop(ctx),
                ),
                ListTile(
                  leading: const Icon(Icons.block, color: Colors.red),
                  title: const Text('拉黑', style: TextStyle(color: Colors.red)),
                  onTap: () => Navigator.pop(ctx),
                ),
              ],
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title:
                    const Text('清除聊天记录', style: TextStyle(color: Colors.red)),
                onTap: () {
                  context.read<ChatProvider>().clearChatHistory(conv.id);
                  Navigator.pop(ctx);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showUserSearch() async {
    final query = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final controller = TextEditingController();
        return AlertDialog(
          title: const Text('搜索用户'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: '输入用户名或昵称',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: const Text('搜索'),
            ),
          ],
        );
      },
    );

    if (query == null || query.isEmpty) return;

    final users = await AuthService.searchUsers(query);
    if (!mounted || users.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('未找到用户')),
        );
      }
      return;
    }

    // Show search results
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('选择用户',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: users.map((u) {
                  final uid = u['id'] as String? ?? '';
                  final name = u['nickname'] as String? ?? '';
                  if (uid == widget.userId) return const SizedBox.shrink();
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: AppColors.primary,
                      child: Text(name.isNotEmpty ? name[0].toUpperCase() : '?',
                          style: const TextStyle(color: Colors.white)),
                    ),
                    title: Text(name),
                    subtitle: Text('@${u['username'] ?? ''}'),
                    onTap: () async {
                      Navigator.pop(ctx);
                      final chatProvider = context.read<ChatProvider>();
                      final convId =
                          await chatProvider.createConversation(uid, name);
                      if (convId != null && mounted) {
                        final conv = ConversationModel(
                          id: convId,
                          peerId: uid,
                          peerName: name,
                        );
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ChatDetailScreen(conversation: conv),
                          ),
                        );
                      }
                    },
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _logout() async {
    await AuthService.logout();
    if (mounted) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      drawer: Drawer(
        child: SafeArea(
          child: Column(
            children: [
              // Drawer header
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                color: AppColors.primary,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 30,
                      backgroundColor: Colors.white24,
                      child: Text(
                        widget.nickname.isNotEmpty
                            ? widget.nickname[0].toUpperCase()
                            : '?',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      widget.nickname,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '@${widget.username}',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
              // Drawer items
              ListTile(
                leading: const Icon(Icons.settings),
                title: const Text('设置'),
                onTap: () {
                  Navigator.pop(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.people),
                title: const Text('好友管理'),
                onTap: () {
                  Navigator.pop(context);
                },
              ),
              const Spacer(),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.logout, color: Colors.red),
                title: const Text('退出登录',
                    style: TextStyle(color: Colors.red)),
                onTap: () {
                  Navigator.pop(context);
                  _logout();
                },
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Orange navigation bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
              color: AppColors.primary,
              child: Row(
                children: [
                  Builder(
                    builder: (ctx) => IconButton(
                      icon: const Icon(Icons.menu, color: Colors.white),
                      onPressed: () => Scaffold.of(ctx).openDrawer(),
                    ),
                  ),
                  const Spacer(),
                  // Title
                  const Text(
                    '聊天',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.videocam, color: Colors.white),
                    onPressed: _showUserSearch,
                  ),
                ],
              ),
            ),
            // Network banner
            const NetworkBanner(),
            // Search bar
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: TextField(
                controller: _searchController,
                onChanged: (query) {
                  context.read<ChatProvider>().setSearchQuery(query);
                },
                decoration: InputDecoration(
                  hintText: '搜索联系人备注/昵称...',
                  hintStyle: const TextStyle(color: AppColors.textHint),
                  prefixIcon: const Icon(Icons.search,
                      color: AppColors.textSecondary, size: 22),
                  filled: true,
                  fillColor: AppColors.background,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
            // Invite friends entry
            Container(
              color: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: GestureDetector(
                onTap: _showUserSearch,
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Icon(Icons.person_add,
                          color: AppColors.primary, size: 22),
                    ),
                    const SizedBox(width: 12),
                    const Text(
                      'Invite Friends',
                      style: TextStyle(
                        fontSize: 15,
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1, color: AppColors.divider),
            // Conversation list
            Expanded(
              child: Consumer<ChatProvider>(
                builder: (context, chatProvider, child) {
                  if (chatProvider.isLoading &&
                      chatProvider.conversations.isEmpty) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final starred = chatProvider.starredConversations;
                  final system = chatProvider.systemConversations;
                  final normal = chatProvider.normalConversations;
                  final notes = chatProvider.notesConversations;

                  if (starred.isEmpty &&
                      system.isEmpty &&
                      normal.isEmpty &&
                      notes.isEmpty) {
                    return const Center(
                      child: Text(
                        '暂无会话\n点击右上角 + 搜索好友',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 16,
                        ),
                      ),
                    );
                  }

                  // Build list sections
                  final sections = <Widget>[];

                  if (notes.isNotEmpty) {
                    sections.add(_sectionHeader('我的笔记'));
                    sections.addAll(notes.map((c) =>
                        _buildConversationItem(c)));
                  }

                  if (starred.isNotEmpty) {
                    sections.add(_sectionHeader('Starred'));
                    sections.addAll(starred.map((c) =>
                        _buildConversationItem(c)));
                  }

                  if (system.isNotEmpty) {
                    sections.add(_sectionHeader('Walkie'));
                    sections.addAll(system.map((c) =>
                        _buildConversationItem(c)));
                  }

                  for (final c in normal) {
                    sections.add(_buildConversationItem(c));
                  }

                  return ListView(
                    padding: EdgeInsets.zero,
                    children: sections,
                  );
                },
              ),
            ),
          ],
        ),
      ),
      // New conversation FAB
      floatingActionButton: FloatingActionButton(
        onPressed: _showUserSearch,
        backgroundColor: AppColors.primary,
        child: const Icon(Icons.edit, color: Colors.white),
      ),
    );
  }

  Widget _sectionHeader(String title) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      color: AppColors.background,
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.textSecondary,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _buildConversationItem(ConversationModel conv) {
    return Container(
      color: Colors.white,
      child: Column(
        children: [
          ConversationTile(
            conversation: conv,
            onTap: () => _onConversationTap(conv),
            onLongPress: () => _onConversationLongPress(conv),
          ),
          const Divider(
            height: 1,
            indent: 16 + 50 + 12,
            color: AppColors.divider,
          ),
        ],
      ),
    );
  }
}
