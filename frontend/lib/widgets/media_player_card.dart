import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../theme/aegis_theme.dart';

class MediaPlayerCard extends StatefulWidget {
  final String mediaType; // 'audio' | 'video'
  final String mediaUrl;

  const MediaPlayerCard({
    super.key,
    required this.mediaType,
    required this.mediaUrl,
  });

  @override
  State<MediaPlayerCard> createState() => _MediaPlayerCardState();
}

class _MediaPlayerCardState extends State<MediaPlayerCard> {
  AudioPlayer? _audioPlayer;
  bool _audioPlaying = false;
  Duration _audioDuration = Duration.zero;
  Duration _audioPosition = Duration.zero;

  VideoPlayerController? _videoController;
  bool _videoInitialized = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.mediaType == 'audio') {
      _initAudio();
    } else if (widget.mediaType == 'video') {
      _initVideo();
    }
  }

  void _initAudio() {
    final player = AudioPlayer();
    _audioPlayer = player;
    player.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      setState(() => _audioPlaying = state == PlayerState.playing);
    });
    player.onDurationChanged.listen((d) {
      if (!mounted) return;
      setState(() => _audioDuration = d);
    });
    player.onPositionChanged.listen((p) {
      if (!mounted) return;
      setState(() => _audioPosition = p);
    });
  }

  Future<void> _initVideo() async {
    try {
      final controller = VideoPlayerController.networkUrl(
        Uri.parse(widget.mediaUrl),
      );
      _videoController = controller;
      await controller.initialize();
      if (!mounted) return;
      setState(() => _videoInitialized = true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not load video message.');
    }
  }

  Future<void> _toggleAudio() async {
    final player = _audioPlayer;
    if (player == null) return;
    try {
      if (_audioPlaying) {
        await player.pause();
      } else {
        await player.play(UrlSource(widget.mediaUrl));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not play audio message.');
    }
  }

  @override
  void dispose() {
    _audioPlayer?.dispose();
    _videoController?.dispose();
    super.dispose();
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const Icon(Icons.error_outline, color: AegisTheme.sosCoral),
              const SizedBox(width: 8),
              Expanded(child: Text(_error!)),
            ],
          ),
        ),
      );
    }

    if (widget.mediaType == 'audio') {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              IconButton.filled(
                onPressed: _toggleAudio,
                icon: Icon(
                  _audioPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Audio Help Message',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    LinearProgressIndicator(
                      value: _audioDuration.inMilliseconds > 0
                          ? (_audioPosition.inMilliseconds /
                                  _audioDuration.inMilliseconds)
                              .clamp(0.0, 1.0)
                          : 0,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_formatDuration(_audioPosition)} / ${_formatDuration(_audioDuration)}',
                      style: const TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (widget.mediaType == 'video') {
      return Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(14, 12, 14, 8),
              child: Row(
                children: [
                  Icon(Icons.videocam_rounded, color: AegisTheme.primaryTeal),
                  SizedBox(width: 8),
                  Text(
                    'Video Help Message',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            if (!_videoInitialized)
              const SizedBox(
                height: 180,
                child: Center(child: CircularProgressIndicator()),
              )
            else
              Stack(
                alignment: Alignment.center,
                children: [
                  AspectRatio(
                    aspectRatio: _videoController!.value.aspectRatio,
                    child: VideoPlayer(_videoController!),
                  ),
                  IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black54,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () {
                      setState(() {
                        if (_videoController!.value.isPlaying) {
                          _videoController!.pause();
                        } else {
                          _videoController!.play();
                        }
                      });
                    },
                    icon: Icon(
                      _videoController!.value.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 32,
                    ),
                  ),
                ],
              ),
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }
}
