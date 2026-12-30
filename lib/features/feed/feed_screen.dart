import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../state/app_state.dart';
import '../profile/user_profile_screen.dart';
import '../stories/stories_screen.dart';
import 'comments_screen.dart';
import 'post_card.dart';

class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key});

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  List<dynamic> _posts = [];
  final Set<int> _liking = {};
  bool _loading = true;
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
      final data = await context.read<AppState>().api.get(
        '/posts',
        query: {'scope': 'feed', 'limit': 30, 'offset': 0},
      );
      if (mounted) {
        setState(
          () => _posts = List<dynamic>.from(data['posts'] as List? ?? const []),
        );
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createPost() async {
    final draft = await showModalBottomSheet<_PostDraft>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _CreatePostSheet(),
    );
    if (draft == null || !mounted) return;
    try {
      final api = context.read<AppState>().api;
      final image = draft.image;
      if (image == null) {
        await api.post('/posts', data: {'content': draft.content});
      } else {
        final bytes = await image.readAsBytes();
        if (bytes.length > 50 * 1024 * 1024) {
          throw ApiException('Images must be 50 MB or smaller.', 413);
        }
        if (!mounted) return;
        await api.upload('/posts', {
          'content': draft.content,
          'image': MultipartFile.fromBytes(bytes, filename: image.name),
        });
      }
      await _load();
    } on ApiException catch (e) {
      _showError(e.message);
    } catch (e) {
      _showError('Could not create post: $e');
    }
  }

  Future<void> _toggleLike(Map<String, dynamic> post) async {
    final id = post['id'] as int;
    if (!_liking.add(id)) return;
    setState(() {});
    try {
      final data = await context.read<AppState>().api.post('/posts/$id/like');
      if (mounted) {
        setState(() {
          post['liked_by_me'] = data['liked'];
          post['like_count'] = data['like_count'];
        });
      }
    } on ApiException catch (e) {
      _showError(e.message);
    } finally {
      _liking.remove(id);
      if (mounted) setState(() {});
    }
  }

  Future<void> _openComments(int postId, int postOwnerId) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            CommentsScreen(postId: postId, postOwnerId: postOwnerId),
      ),
    );
    await _load();
  }

  Future<void> _deletePost(int postId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete post?'),
        content: const Text('This post will be permanently removed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await context.read<AppState>().api.delete('/posts/$postId');
      await _load();
    } on ApiException catch (e) {
      _showError(e.message);
    }
  }

  void _openProfile(int userId) {
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => UserProfileScreen(userId: userId),
      ),
    );
  }

  void _showError(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AppState>().user;
    return Scaffold(
      appBar: AppBar(
        title: const Text('NMS Social'),
        actions: [
          IconButton(
            tooltip: 'Stories',
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute<void>(builder: (_) => const StoriesScreen()),
            ),
            icon: const Icon(Icons.auto_awesome_outlined),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _createPost,
        tooltip: 'Create post',
        child: const Icon(Icons.add),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  const SizedBox(height: 100),
                  Center(child: Text(_error!)),
                  Center(
                    child: TextButton(
                      onPressed: _load,
                      child: const Text('Retry'),
                    ),
                  ),
                ],
              )
            : _posts.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  const SizedBox(height: 110),
                  Icon(
                    Icons.dynamic_feed_outlined,
                    size: 56,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: Text(
                      'Your feed is quiet',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Center(
                    child: Text('Add a friend or share the first post ✨'),
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: FilledButton.icon(
                      onPressed: _createPost,
                      icon: const Icon(Icons.add),
                      label: const Text('Create a post'),
                    ),
                  ),
                ],
              )
            : ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(12),
                itemCount: _posts.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (_, index) {
                  final post = _posts[index] as Map<String, dynamic>;
                  final id = post['id'] as int;
                  final isMine = post['user_id'] == me?['id'];
                  return PostCard(
                    post: post,
                    onLike: () => _toggleLike(post),
                    onComment: () => _openComments(id, post['user_id'] as int),
                    onAuthorTap: () => _openProfile(post['user_id'] as int),
                    onLikeLoading: _liking.contains(id),
                    onDelete: (isMine || me?['is_admin'] == true)
                        ? () => _deletePost(id)
                        : null,
                  );
                },
              ),
      ),
    );
  }
}

class _PostDraft {
  const _PostDraft({required this.content, this.image});
  final String content;
  final XFile? image;
}

class _CreatePostSheet extends StatefulWidget {
  const _CreatePostSheet();

  @override
  State<_CreatePostSheet> createState() => _CreatePostSheetState();
}

class _CreatePostSheetState extends State<_CreatePostSheet> {
  final _content = TextEditingController();
  XFile? _image;
  bool _picking = false;

  @override
  void dispose() {
    _content.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    setState(() => _picking = true);
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 88,
        maxWidth: 2000,
      );
      if (mounted && image != null) setState(() => _image = image);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Unable to select image: $e')));
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _submit() {
    if (_content.text.trim().isEmpty && _image == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Write something or attach a photo.')),
      );
      return;
    }
    Navigator.pop(
      context,
      _PostDraft(content: _content.text.trim(), image: _image),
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
          Text('Create a post', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(
            controller: _content,
            maxLines: 4,
            maxLength: 2000,
            decoration: const InputDecoration(
              hintText: 'What would you like to share? 😊',
              border: OutlineInputBorder(),
            ),
          ),
          if (_image != null)
            FutureBuilder(
              future: _image!.readAsBytes(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const SizedBox(
                    height: 100,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                return ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(
                    snapshot.data!,
                    height: 180,
                    fit: BoxFit.cover,
                  ),
                );
              },
            ),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: _picking ? null : _pickImage,
                icon: const Icon(Icons.image_outlined),
                label: Text(_picking ? 'Opening...' : 'Photo'),
              ),
              if (_image != null)
                IconButton(
                  tooltip: 'Remove photo',
                  onPressed: () => setState(() => _image = null),
                  icon: const Icon(Icons.close),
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
