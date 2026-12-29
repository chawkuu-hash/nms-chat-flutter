import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../state/app_state.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  Map<String, dynamic>? _overview;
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
      final data = await context.read<AppState>().api.get('/admin/overview');
      setState(() => _overview = Map<String, dynamic>.from(data as Map));
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _ban(int id) async {
    await context.read<AppState>().api.post(
      '/admin/users/$id/ban',
      data: {'reason': 'Banned from Flutter admin'},
    );
    await _load();
  }

  Future<void> _unban(int id) async {
    await context.read<AppState>().api.post('/admin/users/$id/unban');
    await _load();
  }

  Future<void> _deletePost(int id) async {
    await context.read<AppState>().api.delete('/admin/posts/$id');
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final stats = _overview?['stats'] is Map
        ? _overview!['stats'] as Map
        : const {};
    final users = List<dynamic>.from(_overview?['users'] as List? ?? const []);
    final posts = List<dynamic>.from(
      _overview?['recent_posts'] as List? ?? const [],
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Admin')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? ListView(children: [Center(child: Text(_error!))])
            : ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: stats.entries
                        .take(8)
                        .map(
                          (entry) => SizedBox(
                            width: 150,
                            child: Card(
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${entry.key}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelMedium,
                                    ),
                                    Text(
                                      '${entry.value}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineSmall,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 16),
                  Text('Users', style: Theme.of(context).textTheme.titleLarge),
                  ...users.map((item) {
                    final user = item as Map;
                    final banned =
                        user['is_banned'] == true || user['is_banned'] == 1;
                    return ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.person)),
                      title: Text(user['username'].toString()),
                      subtitle: Text(user['phone'].toString()),
                      trailing: TextButton(
                        onPressed: () => banned
                            ? _unban(user['id'] as int)
                            : _ban(user['id'] as int),
                        child: Text(banned ? 'Unban' : 'Ban'),
                      ),
                    );
                  }),
                  const SizedBox(height: 16),
                  Text(
                    'Recent posts',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  ...posts.map((item) {
                    final post = item as Map;
                    return ListTile(
                      title: Text(post['content']?.toString() ?? 'Image post'),
                      trailing: IconButton(
                        onPressed: () => _deletePost(post['id'] as int),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    );
                  }),
                ],
              ),
      ),
    );
  }
}
