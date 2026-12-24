import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../../data/api.dart';
import '../../data/content.dart';
import '../../data/network.dart';
import '../../data/player.dart';
import '../core/icons.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'surah.dart' show BackArrow;

class LivePage extends StatefulWidget {
  const LivePage({super.key});
  @override
  State<LivePage> createState() => _LivePageState();
}

class _LivePageState extends State<LivePage> {
  ({String? makkah, String? madinah})? _streams;
  bool _failed = false, _busy = false;
  bool _makkah = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.watch<Network>().online && _streams == null) _load();
  }

  Future<void> _load() async {
    if (_busy) return;
    _busy = true;
    try {
      final s = await context.read<Content>().api.liveStreams();
      if (mounted) {
        setState(() {
          _streams = s;
          _failed = false;
        });
      }
    } on ApiException {
      if (mounted) setState(() => _failed = true);
    }
    _busy = false;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t, online = context.watch<Network>().online, s = _streams;
    final url = s == null ? null : (_makkah ? s.makkah : s.madinah);
    return Scaffold(
      appBar: AppBar(leading: const BackArrow(), title: Text(t('live'))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          ContentWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(t('liveTitle'), style: context.type.headlineMedium),
                const SizedBox(height: 16),
                if (!online)
                  Message(icon: Ph.wifiSlash, text: t('liveOffline'))
                else if (_failed || (s != null && s.makkah == null && s.madinah == null))
                  LoadError(text: t('liveError'), onRetry: _load)
                else if (s == null)
                  const Skeleton(count: 1, height: 200)
                else ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (s.makkah != null) ChoicePill(label: t('makkah'), selected: _makkah, onTap: () => setState(() => _makkah = true)),
                      if (s.madinah != null) ChoicePill(label: t('madinah'), selected: !_makkah, onTap: () => setState(() => _makkah = false)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (url != null) _Stream(key: ValueKey(url), url: url),
                  const SizedBox(height: 14),
                  Text(t(_makkah ? 'liveFrom' : 'liveFromMadinah'), style: context.type.titleLarge),
                  Text(t('liveSource'), style: context.type.bodySmall!.copyWith(color: context.inks.muted)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Stream extends StatefulWidget {
  const _Stream({super.key, required this.url});
  final String url;
  @override
  State<_Stream> createState() => _StreamState();
}

class _StreamState extends State<_Stream> {
  VideoPlayerController? _video;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    final old = _video;
    final video = _video = VideoPlayerController.networkUrl(Uri.parse(widget.url), formatHint: VideoFormat.hls);
    setState(() => _failed = false);
    await old?.dispose();
    try {
      await video.initialize();
      if (!mounted || _video != video) return;
      video.addListener(_onChange);
      context.read<Player>().pause(); // so the two never sound together
      await video.play();
    } on Object {
      if (mounted && _video == video) setState(() => _failed = true);
    }
  }

  void _onChange() {
    if (!mounted) return;
    if (_video!.value.hasError) _failed = true;
    setState(() {});
  }

  @override
  void dispose() {
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t, v = _video!.value;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: AspectRatio(
        aspectRatio: v.isInitialized && v.aspectRatio > 0 ? v.aspectRatio : 16 / 9,
        child: ColoredBox(
          color: Inks.lapisDeep,
          child: _failed
              ? Center(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(t('liveStopped'), style: context.type.bodyMedium!.copyWith(color: Colors.white), textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        PillButton(label: t('retry'), look: Look.onLapis, onPressed: _open),
                      ],
                    ),
                  ),
                )
              : !v.isInitialized
              ? const Center(child: CircularProgressIndicator(color: Inks.sky))
              : Semantics(
                  button: true,
                  label: t(v.isPlaying ? 'pause' : 'watchLive'),
                  child: GestureDetector(
                    onTap: () {
                      if (!v.isPlaying) context.read<Player>().pause();
                      v.isPlaying ? _video!.pause() : _video!.play();
                    },
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        VideoPlayer(_video!),
                        if (v.isBuffering) const Center(child: CircularProgressIndicator(color: Inks.sky)),
                        if (!v.isPlaying && !v.isBuffering)
                          const Center(
                            child: DecoratedBox(
                              decoration: BoxDecoration(color: Color(0x99000000), shape: BoxShape.circle),
                              child: Padding(padding: EdgeInsets.all(18), child: Icon(Ph.playFill, color: Colors.white, size: 30)),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
