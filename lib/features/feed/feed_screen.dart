import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_config.dart';
import '../../core/api_client.dart';
import '../../state/app_state.dart';

class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key});

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  List<dynamic> _posts = [];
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
      final api = context.read<AppState>().api;
      final data = await api.get(
        '/posts',
        query: {'scope': 'feed', 'limit': 30, 'offset': 0},
      );
      setState(
        () => _posts = List<dynamic>.from(data['posts'] as List? ?? const []),
      );
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createPost() async {
    final content = TextEditingController();
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
          left: 16,
          right: 16,
          top: 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: content,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: 'What are you thinking?',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Post'),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (result != true) return;
    try {
      await context.read<AppState>().api.post(
        '/posts',
        data: {'content': content.text.trim()},
      );
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _toggleLike(int id) async {
    try {
      final data = await context.read<AppState>().api.post('/posts/$id/like');
      setState(() {
        for (final post in _posts) {
          if (post['id'] == id) {
            post['liked_by_me'] = data['liked'];
            post['like_count'] = data['like_count'];
          }
        }
      });
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('NMS Feed')),
      floatingActionButton: FloatingActionButton(
        onPressed: _createPost,
        child: const Icon(Icons.add),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? ListView(
                children: [
                  const SizedBox(height: 100),
                  Center(child: Text(_error!)),
                ],
              )
            : ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: _posts.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (_, index) {
                  final post = _posts[index] as Map<String, dynamic>;
                  final url = AppConfig.mediaUrl(post['image_url']);
                  return Card(
                    clipBehavior: Clip.antiAlias,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            post['username']?.toString() ?? 'User',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          if ((post['content']?.toString() ?? '').isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Text(post['content'].toString()),
                            ),
                          if (url.isNotEmpty)
                            CachedNetworkImage(
                              imageUrl: url,
                              height: 220,
                              width: double.infinity,
                              fit: BoxFit.cover,
                            ),
                          Row(
                            children: [
                              IconButton(
                                onPressed: () => _toggleLike(post['id'] as int),
                                icon: Icon(
                                  post['liked_by_me'] == true
                                      ? Icons.favorite
                                      : Icons.favorite_border,
                                  color: post['liked_by_me'] == true
                                      ? Colors.red
                                      : null,
                                ),
                              ),
                              Text('${post['like_count'] ?? 0}'),
                              const SizedBox(width: 8),
                              const Icon(Icons.chat_bubble_outline, size: 20),
                              const SizedBox(width: 4),
                              Text('${post['comment_count'] ?? 0}'),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
