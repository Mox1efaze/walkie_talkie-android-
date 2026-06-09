import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../models/conversation_model.dart';
import '../models/message_model.dart';
import '../providers/chat_provider.dart';
import '../widgets/network_banner.dart';
import '../widgets/message_bubble.dart';
import '../widgets/chat_input_toolbar.dart';
import '../utils/constants.dart';

class ChatDetailScreen extends StatefulWidget {
  final ConversationModel conversation;

  const ChatDetailScreen({super.key, required this.conversation});

  @override
  State<ChatDetailScreen> createState() => _ChatDetailScreenState();
}

class _ChatDetailScreenState extends State<ChatDetailScreen> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chatProvider = context.read<ChatProvider>();
      chatProvider.loadMessages(widget.conversation.id);
      // Clear unread badge when entering the chat
      chatProvider.clearUnreadCount(widget.conversation.id);
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            // Top orange navigation bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              color: AppColors.primary,
              child: Row(
                children: [
                  // Back button
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 4),
                  // Avatar + Name
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: Colors.white24,
                    child: Text(
                      widget.conversation.peerName.isNotEmpty
                          ? widget.conversation.peerName[0].toUpperCase()
                          : '?',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.conversation.peerName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Star button
                  IconButton(
                    icon: Icon(
                      widget.conversation.isStarred
                          ? Icons.star
                          : Icons.star_border,
                      color: Colors.white,
                      size: 22,
                    ),
                    onPressed: () {
                      context
                          .read<ChatProvider>()
                          .toggleStarConversation(widget.conversation.id);
                    },
                  ),
                  // Speaker toggle
                  Consumer<ChatProvider>(
                    builder: (context, chatProvider, child) {
                      return IconButton(
                        icon: Icon(
                          chatProvider.isSpeakerMode
                              ? Icons.volume_up
                              : Icons.hearing,
                          color: Colors.white,
                          size: 22,
                        ),
                        onPressed: () {
                          chatProvider.toggleSpeakerMode();
                        },
                      );
                    },
                  ),
                  // Settings
                  IconButton(
                    icon: const Icon(Icons.settings, color: Colors.white),
                    onPressed: () {
                      _showSettingsMenu(context);
                    },
                  ),
                ],
              ),
            ),
            // Network banner
            const NetworkBanner(),
            // Messages area
            Expanded(
              child: Consumer<ChatProvider>(
                builder: (context, chatProvider, child) {
                  if (chatProvider.isLoading) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final messages = chatProvider.currentMessages;

                  if (messages.isEmpty) {
                    return const Center(
                      child: Text(
                        '暂无消息，开始聊天吧',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 15,
                        ),
                      ),
                    );
                  }

                  // Group messages by date
                  final groupedMessages = _groupMessagesByDate(messages);

                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    _scrollToBottom();
                  });

                  return GestureDetector(
                    onTap: () => FocusScope.of(context).unfocus(),
                    child: ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.only(top: 8, bottom: 8),
                      itemCount: groupedMessages.length,
                      itemBuilder: (context, index) {
                        final entry = groupedMessages.entries.elementAt(index);
                        return Column(
                          children: [
                            // Date separator
                            Container(
                              margin: const EdgeInsets.symmetric(
                                  vertical: 8, horizontal: 100),
                              padding: const EdgeInsets.symmetric(
                                  vertical: 4, horizontal: 12),
                              decoration: BoxDecoration(
                                color: Colors.grey[200],
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                entry.key,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                            // Messages for this date
                            ...entry.value.map((msg) => MessageBubble(
                                  message: msg,
                                  isOwn: msg.senderId == context.read<ChatProvider>().userId,
                                )),
                          ],
                        );
                      },
                    ),
                  );
                },
              ),
            ),
            // Input toolbar
            ChatInputToolbar(conversationId: widget.conversation.id),
          ],
        ),
      ),
    );
  }

  Map<String, List<MessageModel>> _groupMessagesByDate(
      List<MessageModel> messages) {
    final grouped = <String, List<MessageModel>>{};
    for (final msg in messages) {
      final date = DateTime.fromMillisecondsSinceEpoch(msg.timestamp);
      final key = _isToday(date)
          ? '今天'
          : _isYesterday(date)
              ? '昨天'
              : DateFormat('yyyy/MM/dd').format(date);
      grouped.putIfAbsent(key, () => []).add(msg);
    }
    return grouped;
  }

  bool _isToday(DateTime date) {
    final now = DateTime.now();
    return date.year == now.year &&
        date.month == now.month &&
        date.day == now.day;
  }

  bool _isYesterday(DateTime date) {
    final yesterday =
        DateTime.now().subtract(const Duration(days: 1));
    return date.year == yesterday.year &&
        date.month == yesterday.month &&
        date.day == yesterday.day;
  }

  void _showSettingsMenu(BuildContext context) {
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
              if (!widget.conversation.isNotes &&
                  !widget.conversation.id.startsWith('notes_')) ...[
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
                title: const Text('清除聊天记录',
                    style: TextStyle(color: Colors.red)),
                onTap: () {
                  context
                      .read<ChatProvider>()
                      .clearChatHistory(widget.conversation.id);
                  Navigator.pop(ctx);
                },
              ),
              ListTile(
                leading: const Icon(Icons.push_pin,
                    color: AppColors.textSecondary),
                title: const Text('置顶会话'),
                onTap: () => Navigator.pop(ctx),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
