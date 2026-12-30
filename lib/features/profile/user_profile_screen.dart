import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/app_config.dart';
import '../../state/app_state.dart';
import '../chat/chat_screen.dart';
import '../feed/comments_screen.dart';
import '../feed/post_card.dart';

class UserProfileScreen extends StatefulWidget {
  const UserProfileScreen({super.key, required this.userId});

  final int userId;

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  Map<String, dynamic>? _profile;
  List<dynamic> _posts = [];
  bool _loading = true;
  String? _error;
  final Set<int> _liking = {};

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
      final api = context.read<AppState>().api;
      final results = await Future.wait([
        api.get('/users/profile', query: {'id': widget.userId}),
        api.get(
          '/posts',
          query: {
            'scope': 'profile',
            'user_id': widget.userId,
            'limit': 30,
            'offset': 0,
          },
        ),
      ]);
      if (!mounted) return;
      setState(() {
        _profile = Map<String, dynamic>.from(results[0] as Map);
        _posts = List<dynamic>.from(results[1]['posts'] as List? ?? const []);
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _message() async {
    try {
      final data = await context.read<AppState>().api.post(
        '/conversations/direct',
        data: {'user_id': widget.userId},
      );
      if (!mounted) return;
      final conversation = data['conversation'] as Map;
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => ConversationScreen(
            conversationId: conversation['id'] as int,
            title: conversation['title']?.toString() ?? 'Chat',
            peerId: widget.userId,
            avatarUrl: conversation['avatar_url']?.toString(),
          ),
        ),
      );
    } on ApiException catch (e) {
      _showError(e.message);
    }
  }

  Future<void> _sendRequest() async {
    try {
      await context.read<AppState>().api.post(
        '/friends/request',
        data: {'target_user_id': widget.userId},
      );
      await _load();
    } on ApiException catch (e) {
      _showError(e.message);
    }
  }

  Future<void> _respond(String action) async {
    try {
      await context.read<AppState>().api.post(
        '/friends/respond',
        data: {'user_id': widget.userId, 'action': action},
      );
      await _load();
    } on ApiException catch (e) {
      _showError(e.message);
    }
  }

  Future<void> _removeFriend() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove friend?'),
        content: const Text('This will remove your friendship.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    try {
      await context.read<AppState>().api.delete('/friends/${widget.userId}');
      await _load();
    } on ApiException catch (e) {
      _showError(e.message);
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

  Future<void> _openComments(int postId) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            CommentsScreen(postId: postId, postOwnerId: widget.userId),
      ),
    );
    await _load();
  }

  void _showError(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Widget _friendAction(String status) {
    switch (status) {
      case 'self':
        return const SizedBox.shrink();
      case 'accepted':
        return OutlinedButton.icon(
          onPressed: _removeFriend,
          icon: const Icon(Icons.check),
          label: const Text('Friends'),
        );
      case 'pending_sent':
        return OutlinedButton.icon(
          onPressed: null,
          icon: Icon(Icons.schedule),
          label: Text('Request sent'),
        );
      case 'pending_received':
        return FilledButton.icon(
          onPressed: () => _respond('accept'),
          icon: const Icon(Icons.person_add),
          label: const Text('Accept request'),
        );
      default:
        return FilledButton.icon(
          onPressed: _sendRequest,
          icon: const Icon(Icons.person_add_alt_1),
          label: const Text('Add friend'),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _profile;
    final user = data?['user'] as Map?;
    final status = data?['friendship_status']?.toString() ?? 'none';
    final avatar = AppConfig.mediaUrl(user?['avatar_url']);
    return Scaffold(
      appBar: AppBar(
        title: Text(user?['username']?.toString() ?? 'Profile'),
        actions: [
          if (status != 'self')
            IconButton(
              tooltip: 'Message',
              onPressed: _message,
              icon: const Icon(Icons.chat_bubble_outline),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!),
                  const SizedBox(height: 8),
                  FilledButton(onPressed: _load, child: const Text('Retry')),
                ],
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  Center(
                    child: CircleAvatar(
                      radius: 52,
                      backgroundImage: avatar.isEmpty
                          ? null
                          : CachedNetworkImageProvider(avatar),
                      child: avatar.isEmpty
                          ? const Icon(Icons.person, size: 48)
                          : null,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    user?['username']?.toString() ?? 'User',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  if ((user?['bio']?.toString() ?? '').isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(user!['bio'].toString(), textAlign: TextAlign.center),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    '${data?['friend_count'] ?? 0} friends  ·  ${data?['post_count'] ?? 0} posts',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 16),
                  if (status != 'self')
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _friendAction(status),
                        FilledButton.tonalIcon(
                          onPressed: _message,
                          icon: const Icon(Icons.chat),
                          label: const Text('Message'),
                        ),
                        if (status == 'pending_received')
                          TextButton(
                            onPressed: () => _respond('reject'),
                            child: const Text('Reject'),
                          ),
                      ],
                    ),
                  const Divider(height: 32),
                  Text('Posts', style: Theme.of(context).textTheme.titleLarge),
                  if (_posts.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: Text('No posts yet')),
                    ),
                  ..._posts.map((item) {
                    final post = item as Map<String, dynamic>;
                    final ownProfile = data?['friendship_status'] == 'self';
                    final isAdmin =
                        context.read<AppState>().user?['is_admin'] == true;
                    return Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: PostCard(
                        post: post,
                        onLike: () => _toggleLike(post),
                        onComment: () => _openComments(post['id'] as int),
                        onAuthorTap: () {},
                        onLikeLoading: _liking.contains(post['id']),
                        onDelete: (ownProfile || isAdmin)
                            ? () async {
                                try {
                                  await context.read<AppState>().api.delete(
                                    '/posts/${post['id']}',
                                  );
                                  await _load();
                                } on ApiException catch (e) {
                                  _showError(e.message);
                                }
                              }
                            : null,
                      ),
                    );
                  }),
                ],
              ),
            ),
    );
  }
}
