import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import '../providers/chat_provider.dart';
import '../utils/constants.dart';

class ChatInputToolbar extends StatefulWidget {
  final String conversationId;

  const ChatInputToolbar({super.key, required this.conversationId});

  @override
  State<ChatInputToolbar> createState() => _ChatInputToolbarState();
}

class _ChatInputToolbarState extends State<ChatInputToolbar> {
  final TextEditingController _textController = TextEditingController();
  bool _isRecording = false;
  bool _isPressing = false;
  int _recordingDuration = 0;

  @override
  void initState() {
    super.initState();
    final chatProvider = context.read<ChatProvider>();
    chatProvider.audioService.onRecordingDurationChanged = (duration) {
      if (mounted) {
        setState(() {
          _recordingDuration = duration;
        });
      }
    };
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _sendTextMessage() {
    final text = _textController.text.trim();
    if (text.isEmpty) return;

    context
        .read<ChatProvider>()
        .sendTextMessage(widget.conversationId, text);
    _textController.clear();
  }

  // ============ Push-to-Talk: Pointer-based PTT ============

  void _onPointerDown(PointerDownEvent event) {
    _isPressing = true;
    _startRecording();
  }

  void _onPointerUp(PointerUpEvent event) {
    _isPressing = false;
    if (_isRecording) {
      _stopRecording();
    }
  }

  void _onPointerCancel(PointerCancelEvent event) {
    _isPressing = false;
    if (_isRecording) {
      _cancelRecording();
    }
  }

  Future<void> _startRecording() async {
    if (!_isPressing) return;

    final chatProvider = context.read<ChatProvider>();
    final path = await chatProvider.audioService.startRecording();

    // User released before recording actually started
    if (!_isPressing) {
      if (path != null) {
        await chatProvider.audioService.deleteRecording(path);
      }
      return;
    }

    if (path != null && mounted) {
      setState(() {
        _isRecording = true;
        _recordingDuration = 0;
      });
    }
  }

  Future<void> _stopRecording() async {
    final chatProvider = context.read<ChatProvider>();
    final path = await chatProvider.audioService.stopRecording();

    if (path != null && mounted) {
      setState(() {
        _isRecording = false;
      });

      // Auto-send audio
      await chatProvider.sendAudioMessage(
        widget.conversationId,
        path,
        _recordingDuration,
      );

      if (mounted) {
        setState(() {
          _recordingDuration = 0;
        });
      }
    }
  }

  Future<void> _cancelRecording() async {
    final chatProvider = context.read<ChatProvider>();
    final path = await chatProvider.audioService.stopRecording();
    if (path != null) {
      await chatProvider.audioService.deleteRecording(path);
    }
    if (mounted) {
      setState(() {
        _isRecording = false;
        _recordingDuration = 0;
      });
    }
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final image = await picker.pickImage(source: ImageSource.gallery);
    if (image != null) {
      if (mounted) {
        Navigator.pop(context); // Close the bottom sheet
        await context
            .read<ChatProvider>()
            .sendImageMessage(widget.conversationId, image.path);
      }
    }
  }

  Future<void> _takePhoto() async {
    final picker = ImagePicker();
    final image = await picker.pickImage(source: ImageSource.camera);
    if (image != null && mounted) {
      Navigator.pop(context); // Close the bottom sheet
      await context
          .read<ChatProvider>()
          .sendImageMessage(widget.conversationId, image.path);
    }
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles();
    if (result != null && mounted) {
      context
          .read<ChatProvider>()
          .sendTextMessage(widget.conversationId, '[文件: ${result.files.single.name}]');
    }
  }

  void _showMoreOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              '更多功能',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _optionButton(Icons.image, '相册', _pickImage),
                _optionButton(Icons.camera_alt, '拍照', _takePhoto),
                _optionButton(Icons.attach_file, '文件', _pickFile),
                _optionButton(Icons.location_on, '位置', () {
                  context
                      .read<ChatProvider>()
                      .sendTextMessage(widget.conversationId, '[位置]');
                  Navigator.pop(context);
                }),
                _optionButton(Icons.emoji_emotions, 'GIF', () {
                  context
                      .read<ChatProvider>()
                      .sendTextMessage(widget.conversationId, '[GIF]');
                  Navigator.pop(context);
                }),
              ],
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _optionButton(IconData icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: AppColors.textSecondary, size: 24),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 4,
            offset: const Offset(0, -1),
          ),
        ],
      ),
      padding: EdgeInsets.only(
        left: 8,
        right: 8,
        top: 8,
        bottom: MediaQuery.of(context).padding.bottom + 8,
      ),
      child: _isRecording ? _buildRecordingIndicator() : _buildNormalInput(),
    );
  }

  Widget _buildNormalInput() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        // More options button
        GestureDetector(
          onTap: _showMoreOptions,
          child: Container(
            padding: const EdgeInsets.all(8),
            child: const Icon(Icons.add_circle_outline,
                color: AppColors.textSecondary, size: 26),
          ),
        ),
        const SizedBox(width: 4),
        // Text input field
        Expanded(
          child: Container(
            constraints: const BoxConstraints(maxHeight: 100),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(20),
            ),
            child: TextField(
              controller: _textController,
              maxLines: 1,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _sendTextMessage(),
              decoration: const InputDecoration(
                hintText: 'Start typing...',
                hintStyle: TextStyle(color: AppColors.textHint),
                border: InputBorder.none,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                isCollapsed: true,
              ),
              style: const TextStyle(fontSize: 15, color: AppColors.textPrimary),
            ),
          ),
        ),
        const SizedBox(width: 4),
        // If has text, show send button; otherwise show record button
        if (_textController.text.isNotEmpty)
          GestureDetector(
            onTap: _sendTextMessage,
            child: Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.send, color: Colors.white, size: 20),
            ),
          )
        else
          Listener(
            onPointerDown: _onPointerDown,
            onPointerUp: _onPointerUp,
            onPointerCancel: _onPointerCancel,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Icon(Icons.mic, color: Colors.white, size: 22),
            ),
          ),
      ],
    );
  }

  Widget _buildRecordingIndicator() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.red.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          // Animated recording icon
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor:
                  const AlwaysStoppedAnimation<Color>(Colors.red),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '录音中 ${_recordingDuration}s',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: Colors.red,
            ),
          ),
          const Spacer(),
          GestureDetector(
            onTap: _stopRecording,
            child: Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text(
                '发送',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
