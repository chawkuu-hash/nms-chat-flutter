import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../state/app_state.dart';

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  final _search = TextEditingController();
  Map<String, dynamic> _data = {};
  List<dynamic> _searchResults = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await context.read<AppState>().api.get('/friends');
      setState(() => _data = Map<String, dynamic>.from(data as Map));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _respond(int userId, String action) async {
    await context.read<AppState>().api.post(
      '/friends/respond',
      data: {'user_id': userId, 'action': action},
    );
    await _load();
  }

  Future<void> _searchUsers() async {
    final query = _search.text.trim();
    if (query.isEmpty) return;
    final data = await context.read<AppState>().api.get(
      '/users/search',
      query: {'q': query},
    );
    setState(
      () => _searchResults = List<dynamic>.from(
        data['users'] as List? ?? const [],
      ),
    );
  }

  Future<void> _request(int userId) async {
    try {
      await context.read<AppState>().api.post(
        '/friends/request',
        data: {'target_user_id': userId},
      );
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final friends = List<dynamic>.from(_data['friends'] as List? ?? const []);
    final incoming = List<dynamic>.from(
      _data['incoming_requests'] as List? ?? const [],
    );
    final outgoing = List<dynamic>.from(
      _data['outgoing_requests'] as List? ?? const [],
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Friends'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Friends'),
            Tab(text: 'Requests'),
            Tab(text: 'Search'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabs,
              children: [
                RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    children: friends.map((item) {
                      final user = item as Map;
                      return ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.person)),
                        title: Text(user['username'].toString()),
                        subtitle: Text(user['phone'].toString()),
                      );
                    }).toList(),
                  ),
                ),
                ListView(
                  children: [
                    for (final item in incoming)
                      Builder(
                        builder: (context) {
                          final user = item as Map;
                          return ListTile(
                            leading: const CircleAvatar(
                              child: Icon(Icons.person_add),
                            ),
                            title: Text(user['username'].toString()),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  onPressed: () =>
                                      _respond(user['id'] as int, 'accept'),
                                  icon: const Icon(Icons.check),
                                ),
                                IconButton(
                                  onPressed: () =>
                                      _respond(user['id'] as int, 'reject'),
                                  icon: const Icon(Icons.close),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    for (final item in outgoing)
                      Builder(
                        builder: (context) {
                          final user = item as Map;
                          return ListTile(
                            leading: const CircleAvatar(
                              child: Icon(Icons.schedule),
                            ),
                            title: Text(user['username'].toString()),
                            subtitle: const Text('Request sent'),
                          );
                        },
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      TextField(
                        controller: _search,
                        decoration: InputDecoration(
                          labelText: 'Username or phone',
                          suffixIcon: IconButton(
                            onPressed: _searchUsers,
                            icon: const Icon(Icons.search),
                          ),
                          border: const OutlineInputBorder(),
                        ),
                        onSubmitted: (_) => _searchUsers(),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: ListView(
                          children: _searchResults.map((item) {
                            final user = item as Map;
                            return ListTile(
                              title: Text(user['username'].toString()),
                              subtitle: Text(user['phone'].toString()),
                              trailing: IconButton(
                                onPressed: () => _request(user['id'] as int),
                                icon: const Icon(Icons.person_add),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
