import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../state/app_state.dart';
import '../profile/user_profile_screen.dart';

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
  bool _searching = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await context.read<AppState>().api.get('/friends');
      if (mounted) setState(() => _data = Map<String, dynamic>.from(data));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _respond(int userId, String action) async {
    try {
      await context.read<AppState>().api.post(
        '/friends/respond',
        data: {'user_id': userId, 'action': action},
      );
      await _load();
    } on ApiException catch (e) {
      _showError(e.message);
    }
  }

  Future<void> _searchUsers() async {
    final query = _search.text.trim();
    if (query.isEmpty) {
      setState(() => _searchResults = []);
      return;
    }
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final data = await context.read<AppState>().api.get(
        '/users/search',
        query: {'q': query},
      );
      if (mounted) {
        setState(
          () => _searchResults = List<dynamic>.from(
            data['users'] as List? ?? const [],
          ),
        );
      }
    } on ApiException catch (e) {
      _showError(e.message);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _request(int userId) async {
    try {
      await context.read<AppState>().api.post(
        '/friends/request',
        data: {'target_user_id': userId},
      );
      await _searchUsers();
      await _load();
    } on ApiException catch (e) {
      _showError(e.message);
    }
  }

  void _showError(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _openProfile(Map user) {
    final id = user['id'];
    if (id is! int) return;
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => UserProfileScreen(userId: id)),
    ).then((_) => _load());
  }

  Widget _empty(String message, {IconData icon = Icons.people_outline}) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 100),
        Icon(icon, size: 48, color: Theme.of(context).colorScheme.outline),
        const SizedBox(height: 12),
        Center(child: Text(message)),
      ],
    );
  }

  Widget _personTile(Map user, {Widget? trailing, String? subtitle}) {
    return ListTile(
      leading: const CircleAvatar(child: Icon(Icons.person_outline)),
      title: Text(user['username']?.toString() ?? 'User'),
      subtitle: Text(subtitle ?? user['phone']?.toString() ?? ''),
      trailing: trailing,
      onTap: () => _openProfile(user),
    );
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
            Tab(text: 'Find people'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _data.isEmpty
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
          : TabBarView(
              controller: _tabs,
              children: [
                RefreshIndicator(
                  onRefresh: _load,
                  child: friends.isEmpty
                      ? _empty('No friends yet. Find people to connect.')
                      : ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: friends
                              .map((item) => _personTile(item as Map))
                              .toList(),
                        ),
                ),
                RefreshIndicator(
                  onRefresh: _load,
                  child: incoming.isEmpty && outgoing.isEmpty
                      ? _empty(
                          'No friend requests',
                          icon: Icons.person_add_alt_1_outlined,
                        )
                      : ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            ...incoming.map((item) {
                              final user = item as Map;
                              return _personTile(
                                user,
                                subtitle: 'Wants to be your friend',
                                trailing: Wrap(
                                  spacing: 0,
                                  children: [
                                    IconButton(
                                      tooltip: 'Accept',
                                      onPressed: () =>
                                          _respond(user['id'] as int, 'accept'),
                                      icon: const Icon(Icons.check_circle),
                                    ),
                                    IconButton(
                                      tooltip: 'Reject',
                                      onPressed: () =>
                                          _respond(user['id'] as int, 'reject'),
                                      icon: const Icon(Icons.cancel_outlined),
                                    ),
                                  ],
                                ),
                              );
                            }),
                            ...outgoing.map(
                              (item) => _personTile(
                                item as Map,
                                subtitle: 'Friend request sent',
                                trailing: const Icon(Icons.schedule),
                              ),
                            ),
                          ],
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      TextField(
                        controller: _search,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          labelText: 'Search by name or phone',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: IconButton(
                            onPressed: _searchUsers,
                            icon: const Icon(Icons.arrow_forward),
                          ),
                          border: const OutlineInputBorder(),
                        ),
                        onSubmitted: (_) => _searchUsers(),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: _searching
                            ? const Center(child: CircularProgressIndicator())
                            : _searchResults.isEmpty
                            ? _empty(
                                _search.text.trim().isEmpty
                                    ? 'Search for friends by name or phone'
                                    : 'No people found',
                              )
                            : ListView(
                                children: _searchResults.map((item) {
                                  final user = item as Map;
                                  final status =
                                      user['friendship_status']?.toString() ??
                                      'none';
                                  Widget? trailing;
                                  if (status == 'none') {
                                    trailing = IconButton(
                                      tooltip: 'Send friend request',
                                      onPressed: () =>
                                          _request(user['id'] as int),
                                      icon: const Icon(Icons.person_add_alt_1),
                                    );
                                  } else if (status == 'pending_sent') {
                                    trailing = const Icon(Icons.schedule);
                                  } else if (status == 'accepted') {
                                    trailing = const Icon(
                                      Icons.check_circle,
                                      color: Colors.green,
                                    );
                                  } else if (status == 'pending_received') {
                                    trailing = IconButton(
                                      tooltip: 'Accept friend request',
                                      onPressed: () =>
                                          _respond(user['id'] as int, 'accept'),
                                      icon: const Icon(Icons.person_add),
                                    );
                                  }
                                  return _personTile(user, trailing: trailing);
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
