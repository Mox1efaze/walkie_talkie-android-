import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:permission_handler/permission_handler.dart';
import '../utils/constants.dart';

class AudioService {
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _player = AudioPlayer();
  final AudioPlayer _speakerPlayer = AudioPlayer();

  bool _isRecording = false;
  bool _isPlaying = false;
  String? _currentRecordingPath;
  String? _currentPlayingPath;
  double _playProgress = 0.0;
  int _recordingDuration = 0;
  Timer? _recordingTimer;

  bool get isRecording => _isRecording;
  bool get isPlaying => _isPlaying;
  String? get currentRecordingPath => _currentRecordingPath;
  double get playProgress => _playProgress;
  int get recordingDuration => _recordingDuration;

  // Playback callbacks
  VoidCallback? onPlaybackStarted;
  VoidCallback? onPlaybackCompleted;
  void Function(double progress)? onPlaybackProgress;
  void Function(int duration)? onRecordingDurationChanged;

  StreamSubscription? _playerSubscription;
  StreamSubscription? _speakerSubscription;

  AudioService() {
    _playerSubscription = _player.onPositionChanged.listen((position) {
      if (_player.source != null) {
        final duration = _player.getDuration();
        duration.then((d) {
          if (d != null && d.inMilliseconds > 0) {
            final progress = position.inMilliseconds / d.inMilliseconds;
            _playProgress = progress.clamp(0.0, 1.0);
            onPlaybackProgress?.call(_playProgress);
          }
        });
      }
    });

    _player.onPlayerComplete.listen((_) {
      _isPlaying = false;
      _playProgress = 0.0;
      onPlaybackCompleted?.call();
    });

    _speakerPlayer.onPlayerComplete.listen((_) {
      _isPlaying = false;
      _playProgress = 0.0;
      onPlaybackCompleted?.call();
    });
  }

  Future<bool> requestMicrophonePermission() async {
    final status = await Permission.microphone.request();
    return status.isGranted;
  }

  Future<bool> requestStoragePermission() async {
    final status = await Permission.storage.request();
    return status.isGranted;
  }

  Future<String?> startRecording() async {
    final hasPermission = await requestMicrophonePermission();
    if (!hasPermission) return null;

    final dir = await getTemporaryDirectory();
    final audioDir = Directory('${dir.path}/${AppConstants.audioTempDir}');
    if (!await audioDir.exists()) {
      await audioDir.create(recursive: true);
    }

    final filePath =
        '${audioDir.path}/audio_${DateTime.now().millisecondsSinceEpoch}.m4a';

    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 128000,
        sampleRate: 44100,
      ),
      path: filePath,
    );

    _isRecording = true;
    _currentRecordingPath = filePath;
    _recordingDuration = 0;

    _recordingTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      _recordingDuration++;
      onRecordingDurationChanged?.call(_recordingDuration);
    });

    return filePath;
  }

  Future<String?> stopRecording() async {
    if (!_isRecording) return null;

    _recordingTimer?.cancel();
    _recordingTimer = null;

    final path = await _recorder.stop();
    _isRecording = false;
    return path ?? _currentRecordingPath;
  }

  Future<void> playAudio(String filePath, {bool useSpeaker = false}) async {
    await stopPlayback();

    _isPlaying = true;
    _currentPlayingPath = filePath;

    final player = useSpeaker ? _speakerPlayer : _player;

    if (filePath.startsWith('http://') || filePath.startsWith('https://')) {
      await player.play(UrlSource(filePath));
    } else {
      await player.play(DeviceFileSource(filePath));
    }

    onPlaybackStarted?.call();
  }

  Future<void> stopPlayback() async {
    await _player.stop();
    await _speakerPlayer.stop();
    _isPlaying = false;
    _playProgress = 0.0;
    _currentPlayingPath = null;
  }

  Future<void> seekTo(double progress) async {
    final duration = await _player.getDuration();
    if (duration != null) {
      final position = (progress * duration.inMilliseconds).round();
      await _player.seek(Duration(milliseconds: position));
    }
  }

  Future<void> setSpeakerMode(bool useSpeaker) async {
    if (_isPlaying && _currentPlayingPath != null) {
      final path = _currentPlayingPath!;
      final wasPlaying = _isPlaying;
      if (wasPlaying) {
        final pos = await _player.getCurrentPosition();
        await stopPlayback();
        final player = useSpeaker ? _speakerPlayer : _player;
        if (path.startsWith('http://') || path.startsWith('https://')) {
          await player.play(UrlSource(path));
        } else {
          await player.play(DeviceFileSource(path));
        }
        if (pos != null && pos.inMilliseconds > 0) {
          await player.seek(pos);
        }
        _isPlaying = true;
        onPlaybackStarted?.call();
      }
    }
  }

  Future<void> deleteRecording(String path) async {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }

  void dispose() {
    _recordingTimer?.cancel();
    _playerSubscription?.cancel();
    _speakerSubscription?.cancel();
    _recorder.dispose();
    _player.dispose();
    _speakerPlayer.dispose();
  }
}
