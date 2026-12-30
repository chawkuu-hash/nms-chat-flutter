import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../../core/api_client.dart';
import '../../core/app_config.dart';
import '../../state/app_state.dart';

class StoriesScreen extends StatefulWidget {
  const StoriesScreen({super.key});

  @override
  State<StoriesScreen> createState() => _StoriesScreenState();
}

class _StoriesScreenState extends State<StoriesScreen> {
  List<dynamic> _stories = [];
  bool _loading = true;
  bool _creating = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await context.read<AppState>().api.get('/stories');
      if (mounted) {
        setState(
          () => _stories = List<dynamic>.from(
            data['stories'] as List? ?? const [],
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createStory() async {
    final draft = await showModalBottomSheet<_StoryDraft>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _CreateStorySheet(),
    );
    if (draft == null || !mounted) return;
    setState(() => _creating = true);
    try {
      if (draft.media == null) {
        await context.read<AppState>().api.upload('/stories', {
          'caption': draft.caption,
        });
      } else {
        final bytes = await draft.media!.readAsBytes();
        if (bytes.length > 50 * 1024 * 1024) {
          throw ApiException('Media must be 50 MB or smaller.', 413);
        }
        if (!mounted) return;
        await context.read<AppState>().api.upload('/stories', {
          'caption': draft.caption,
          'media': MultipartFile.fromBytes(bytes, filename: draft.media!.name),
        });
      }
      await _load();
    } on ApiException catch (e) {
      _showError(e.message);
    } catch (e) {
      _showError('Could not create story: $e');
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  void _showError(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Map<int, List<Map<String, dynamic>>> _groupStories() {
    final groups = <int, List<Map<String, dynamic>>>{};
    for (final item in _stories) {
      final story = Map<String, dynamic>.from(item as Map);
      final id = (story['user_id'] as num).toInt();
      groups.putIfAbsent(id, () => []).add(story);
    }
    return groups;
  }

  Future<void> _openGroup(List<Map<String, dynamic>> group) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => StoryViewerScreen(stories: group),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final grouped = _groupStories();
    final meId = context.watch<AppState>().user?['id'];
    final orderedGroups = grouped.values.toList()
      ..sort((a, b) {
        final aMine = a.first['user_id'] == meId;
        final bMine = b.first['user_id'] == meId;
        return aMine == bMine ? 0 : (aMine ? -1 : 1);
      });
    return Scaffold(
      appBar: AppBar(title: const Text('Stories')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _creating ? null : _createStory,
        icon: _creating
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.add),
        label: Text(_creating ? 'Posting...' : 'Add story'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!),
                  TextButton(onPressed: _load, child: const Text('Retry')),
                ],
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: orderedGroups.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: 150),
                        Icon(
                          Icons.auto_awesome,
                          size: 56,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(height: 12),
                        const Center(child: Text('No active stories')),
                        const Center(
                          child: Text('Share a moment with your friends ✨'),
                        ),
                      ],
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      itemCount: orderedGroups.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, index) {
                        final group = orderedGroups[index];
                        final story = group.last;
                        final avatar = AppConfig.mediaUrl(story['avatar_url']);
                        final isMine = story['user_id'] == meId;
                        final unread = group.any(
                          (item) => item['viewed_by_me'] != true && !isMine,
                        );
                        return ListTile(
                          leading: CircleAvatar(
                            radius: 27,
                            backgroundColor: unread
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context).colorScheme.outlineVariant,
                            child: CircleAvatar(
                              radius: 24,
                              backgroundImage: avatar.isEmpty
                                  ? null
                                  : CachedNetworkImageProvider(avatar),
                              child: avatar.isEmpty
                                  ? const Icon(Icons.person_outline)
                                  : null,
                            ),
                          ),
                          title: Text(
                            isMine
                                ? 'Your story'
                                : story['username']?.toString() ?? 'Friend',
                          ),
                          subtitle: Text(
                            '${group.length} ${group.length == 1 ? 'story' : 'stories'} · ${story['caption'] ?? story['media_type'] ?? ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: isMine
                              ? IconButton(
                                  tooltip: 'Add story',
                                  onPressed: _createStory,
                                  icon: const Icon(Icons.add_circle_outline),
                                )
                              : const Icon(Icons.chevron_right),
                          onTap: () => _openGroup(group),
                        );
                      },
                    ),
            ),
    );
  }
}

class StoryViewerScreen extends StatefulWidget {
  const StoryViewerScreen({super.key, required this.stories});

  final List<Map<String, dynamic>> stories;

  @override
  State<StoryViewerScreen> createState() => _StoryViewerScreenState();
}

class _StoryViewerScreenState extends State<StoryViewerScreen> {
  Future<void> _view(int index) async {
    if (index < 0 || index >= widget.stories.length) return;
    final story = widget.stories[index];
    if (story['viewed_by_me'] == true) return;
    try {
      await context.read<AppState>().api.post('/stories/${story['id']}/view');
      story['viewed_by_me'] = true;
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _view(0));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: PageView.builder(
          itemCount: widget.stories.length,
          onPageChanged: _view,
          itemBuilder: (context, index) {
            final story = widget.stories[index];
            final mediaUrl = AppConfig.mediaUrl(story['media_url']);
            return Stack(
              fit: StackFit.expand,
              children: [
                if (story['media_type'] == 'image' && mediaUrl.isNotEmpty)
                  CachedNetworkImage(
                    imageUrl: mediaUrl,
                    fit: BoxFit.contain,
                    errorWidget: (_, _, _) => const Center(
                      child: Icon(
                        Icons.broken_image_outlined,
                        color: Colors.white,
                        size: 56,
                      ),
                    ),
                  )
                else if (story['media_type'] == 'video' && mediaUrl.isNotEmpty)
                  _StoryVideo(url: mediaUrl)
                else
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Color(0xFF3949AB), Color(0xFF8E24AA)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      story['caption']?.toString() ?? '',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 30,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                Positioned(
                  left: 16,
                  right: 16,
                  top: 12,
                  child: Row(
                    children: List.generate(
                      widget.stories.length,
                      (segment) => Expanded(
                        child: Container(
                          height: 3,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: BoxDecoration(
                            color: segment <= index
                                ? Colors.white
                                : Colors.white38,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 16,
                  right: 8,
                  top: 24,
                  child: Row(
                    children: [
                      const CircleAvatar(
                        radius: 18,
                        child: Icon(Icons.person, size: 18),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          story['username']?.toString() ?? 'Friend',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close, color: Colors.white),
                      ),
                    ],
                  ),
                ),
                if (story['media_type'] != 'text' &&
                    (story['caption']?.toString() ?? '').isNotEmpty)
                  Positioned(
                    left: 20,
                    right: 20,
                    bottom: 32,
                    child: Text(
                      story['caption'].toString(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        shadows: [Shadow(blurRadius: 8, color: Colors.black)],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _StoryVideo extends StatefulWidget {
  const _StoryVideo({required this.url});
  final String url;

  @override
  State<_StoryVideo> createState() => _StoryVideoState();
}

class _StoryVideoState extends State<_StoryVideo> {
  late final VideoPlayerController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    _controller
        .initialize()
        .then((_) {
          if (mounted) {
            setState(() {});
            _controller
              ..setLooping(true)
              ..play();
          }
        })
        .catchError((Object error) {
          if (mounted) setState(() => _error = 'Unable to load this video.');
        });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Center(
        child: Text(_error!, style: const TextStyle(color: Colors.white)),
      );
    }
    if (!_controller.value.isInitialized) {
      return const Center(child: CircularProgressIndicator());
    }
    return Center(
      child: AspectRatio(
        aspectRatio: _controller.value.aspectRatio,
        child: VideoPlayer(_controller),
      ),
    );
  }
}

class _StoryDraft {
  const _StoryDraft({required this.caption, this.media});
  final String caption;
  final XFile? media;
}

class _CreateStorySheet extends StatefulWidget {
  const _CreateStorySheet();

  @override
  State<_CreateStorySheet> createState() => _CreateStorySheetState();
}

class _CreateStorySheetState extends State<_CreateStorySheet> {
  final _caption = TextEditingController();
  XFile? _media;
  bool _picking = false;

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  Future<void> _pickMedia() async {
    setState(() => _picking = true);
    try {
      final media = await ImagePicker().pickMedia(
        imageQuality: 90,
        maxWidth: 1800,
      );
      if (mounted && media != null) setState(() => _media = media);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Unable to select media: $e')));
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _submit() async {
    if (_media == null && _caption.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add text or choose a photo/video.')),
      );
      return;
    }
    Navigator.pop(
      context,
      _StoryDraft(caption: _caption.text.trim(), media: _media),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Create a story', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(
            controller: _caption,
            maxLines: 3,
            maxLength: 500,
            decoration: const InputDecoration(
              hintText: 'Add a caption or share a text story...',
              border: OutlineInputBorder(),
            ),
          ),
          if (_media != null)
            ListTile(
              leading: const Icon(Icons.attach_file),
              title: Text(_media!.name, maxLines: 1),
              trailing: IconButton(
                onPressed: () => setState(() => _media = null),
                icon: const Icon(Icons.close),
              ),
            ),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: _picking ? null : _pickMedia,
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(_picking ? 'Opening...' : 'Photo / video'),
              ),
              const Spacer(),
              FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.send),
                label: const Text('Share'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
