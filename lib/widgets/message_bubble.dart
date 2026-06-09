import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/message_model.dart';
import '../providers/chat_provider.dart';
import '../utils/constants.dart';

class MessageBubble extends StatelessWidget {
  final MessageModel message;
  final bool isOwn;
  final bool showAvatar;

  const MessageBubble({
    super.key,
    required this.message,
    required this.isOwn,
    this.showAvatar = true,
  });

  @override
  Widget build(BuildContext context) {
    final chatProvider = context.read<ChatProvider>();
    final peerName = chatProvider.currentConversation?.peerName ?? '';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        mainAxisAlignment:
            isOwn ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Avatar on the left for received messages
          if (!isOwn && showAvatar)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: CircleAvatar(
                radius: 16,
                backgroundColor: AppColors.primary.withValues(alpha: 0.2),
                child: Text(
                  peerName.isNotEmpty ? peerName[0].toUpperCase() : '?',
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          // Bubble content
          Flexible(
            child: Column(
              crossAxisAlignment: isOwn
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (message.isAudio)
                  _buildAudioBubble()
                else if (message.isText)
                  _buildTextBubble()
                else if (message.isImage)
                  _buildImageBubble()
                else if (message.isLocation)
                  _buildLocationBubble()
                else if (message.isFile)
                  _buildFileBubble()
                else
                  _buildTextBubble(),
                const SizedBox(height: 2),
                _buildTimestampRow(context),
              ],
            ),
          ),
          // Avatar on the right for own messages
          if (isOwn)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: CircleAvatar(
                radius: 16,
                backgroundColor: AppColors.primary,
                child: Text(
                  chatProvider.userNickname.isNotEmpty
                      ? chatProvider.userNickname[0].toUpperCase()
                      : '我',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTimestampRow(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isOwn && message.isSending)
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(
                  strokeWidth: 1.5,
                  valueColor:
                      AlwaysStoppedAnimation<Color>(AppColors.sendingOrange),
                ),
              ),
              SizedBox(width: 4),
              Text(
                '发送中',
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.sendingOrange,
                ),
              ),
            ],
          ),
        if (isOwn && message.isFailed)
          GestureDetector(
            onTap: () {
              context
                  .read<ChatProvider>()
                  .retrySingleMessage(message.id);
            },
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline,
                    color: Colors.red, size: 14),
                SizedBox(width: 4),
                Text(
                  '发送失败，点击重试',
                  style: TextStyle(fontSize: 11, color: Colors.red),
                ),
              ],
            ),
          ),
        Text(
          DateFormat('HH:mm').format(
            DateTime.fromMillisecondsSinceEpoch(message.timestamp),
          ),
          style: const TextStyle(
            fontSize: 11,
            color: AppColors.sentTimeGray,
          ),
        ),
      ],
    );
  }

  Widget _buildTextBubble() {
    return Container(
      constraints: const BoxConstraints(maxWidth: 280),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isOwn ? AppColors.bubbleSent : AppColors.bubbleReceived,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft:
              Radius.circular(isOwn ? 18 : 4),
          bottomRight:
              Radius.circular(isOwn ? 4 : 18),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Text(
        message.content,
        style: const TextStyle(
          fontSize: 15,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }

  Widget _buildAudioBubble() {
    return Consumer<ChatProvider>(
      builder: (context, chatProvider, child) {
        final isCurrentlyPlaying = chatProvider.audioService.isPlaying;

        return Container(
          constraints: const BoxConstraints(maxWidth: 280),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: isOwn ? AppColors.bubbleSent : AppColors.bubbleReceived,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(isOwn ? 18 : 4),
              bottomRight: Radius.circular(isOwn ? 4 : 18),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 2,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Play button
              GestureDetector(
                onTap: () async {
                  // Own message: prefer local file (faster, no network)
                  // Received message: use server URL (local path doesn't exist on recipient device)
                  final path = isOwn
                      ? (message.localFilePath ?? message.fileUrl ?? '')
                      : (message.fileUrl ?? message.localFilePath ?? '');
                  if (path.isEmpty) return;
                  if (isCurrentlyPlaying) {
                    await chatProvider.audioService.stopPlayback();
                  } else {
                    await chatProvider.audioService.playAudio(
                      path,
                      useSpeaker: chatProvider.isSpeakerMode,
                    );
                  }
                },
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isCurrentlyPlaying ? Icons.pause : Icons.play_arrow,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Progress bar
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: chatProvider.audioService.playProgress,
                        backgroundColor: Colors.grey.withValues(alpha: 0.3),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                            AppColors.primary),
                        minHeight: 4,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${message.duration}\'\'',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildImageBubble() {
    return Container(
      constraints: const BoxConstraints(maxWidth: 200, maxHeight: 200),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: message.localFilePath != null &&
                !message.localFilePath!.startsWith('http')
            ? Image.file(
                File(message.localFilePath!),
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) =>
                    const Icon(Icons.broken_image, size: 50),
              )
            : (message.fileUrl != null && message.fileUrl!.isNotEmpty
                ? Image.network(
                    message.fileUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) =>
                        const Icon(Icons.broken_image, size: 50),
                  )
                : const Icon(Icons.image, size: 50)),
      ),
    );
  }

  Widget _buildLocationBubble() {
    return Container(
      constraints: const BoxConstraints(maxWidth: 240),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isOwn ? AppColors.bubbleSent : AppColors.bubbleReceived,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft: Radius.circular(isOwn ? 18 : 4),
          bottomRight: Radius.circular(isOwn ? 4 : 18),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.location_on, color: AppColors.primary, size: 20),
          const SizedBox(width: 6),
          const Text(
            '位置',
            style: TextStyle(fontSize: 14, color: AppColors.textPrimary),
          ),
        ],
      ),
    );
  }

  Widget _buildFileBubble() {
    return Container(
      constraints: const BoxConstraints(maxWidth: 240),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isOwn ? AppColors.bubbleSent : AppColors.bubbleReceived,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft: Radius.circular(isOwn ? 18 : 4),
          bottomRight: Radius.circular(isOwn ? 4 : 18),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.attach_file, color: AppColors.primary, size: 20),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              message.fileName ?? '文件',
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textPrimary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
