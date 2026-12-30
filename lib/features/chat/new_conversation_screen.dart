import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../state/app_state.dart';
import '../profile/user_profile_screen.dart';

class NewConversationScreen extends StatefulWidget {
  const NewConversationScreen({super.key});

  @override
  State<NewConversationScreen> createState() => _NewConversationScreenState();
}

class _NewConversationScreenState extends State<NewConversationScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  final _queryController = TextEditingController();
  final _titleController = TextEditingController();
  final Set<int> _selectedMembers = {};
  List<dynamic> _results = [];
  List<dynamic> _friends = [];
  bool _searching = false;
  bool _creating = false;
  bool _friendsLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadFriends();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _queryController.dispose();
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _searchPeople() async {
    final query = _queryController.text.trim();
    if (query.isEmpty) {
      setState(() => _results = []);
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
          () =>
              _results = List<dynamic>.from(data['users'] as List? ?? const []),
        );
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _loadFriends() async {
    setState(() => _friendsLoading = true);
    try {
      final data = await context.read<AppState>().api.get('/friends');
      if (mounted) {
        setState(
          () => _friends = List<dynamic>.from(
            data['friends'] as List? ?? const [],
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _friendsLoading = false);
    }
  }

  Future<void> _openDirect(Map user) async {
    setState(() => _creating = true);
    try {
      final data = await context.read<AppState>().api.post(
        '/conversations/direct',
        data: {'user_id': user['id']},
      );
      if (mounted) {
        Navigator.pop(
          context,
          Map<String, dynamic>.from(data['conversation'] as Map),
        );
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _createGroup() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Enter a group name.');
      return;
    }
    setState(() {
      _creating = true;
      _error = null;
    });
    try {
      final data = await context.read<AppState>().api.post(
        '/conversations/group',
        data: {'title': title, 'member_ids': _selectedMembers.toList()},
      );
      if (mounted) {
        Navigator.pop(
          context,
          Map<String, dynamic>.from(data['conversation'] as Map),
        );
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Widget _message(String text) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('New conversation'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Direct chat'),
            Tab(text: 'Group chat'),
          ],
        ),
      ),
      body: Column(
        children: [
          if (_error != null)
            MaterialBanner(
              content: Text(_error!),
              actions: [
                TextButton(
                  onPressed: () => setState(() => _error = null),
                  child: const Text('Dismiss'),
                ),
              ],
            ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      TextField(
                        controller: _queryController,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          labelText: 'Find by name or phone',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: IconButton(
                            onPressed: _searchPeople,
                            icon: const Icon(Icons.arrow_forward),
                          ),
                          border: const OutlineInputBorder(),
                        ),
                        onSubmitted: (_) => _searchPeople(),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: _searching || _creating
                            ? const Center(child: CircularProgressIndicator())
                            : _results.isEmpty
                            ? _message(
                                _queryController.text.trim().isEmpty
                                    ? 'Search for a friend to start chatting.'
                                    : 'No users found. Try another name or phone number.',
                              )
                            : ListView(
                                children: _results.map((item) {
                                  final user = item as Map;
                                  final id = user['id'] as int;
                                  return ListTile(
                                    leading: CircleAvatar(
                                      child: Text(
                                        _firstLetter(user['username']),
                                      ),
                                    ),
                                    title: Text(
                                      user['username']?.toString() ?? 'User',
                                    ),
                                    subtitle: Text(
                                      user['phone']?.toString() ?? '',
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          tooltip: 'View profile',
                                          onPressed: () => Navigator.push(
                                            context,
                                            MaterialPageRoute<void>(
                                              builder: (_) =>
                                                  UserProfileScreen(userId: id),
                                            ),
                                          ),
                                          icon: const Icon(
                                            Icons.person_outline,
                                          ),
                                        ),
                                        const Icon(Icons.chat_bubble_outline),
                                      ],
                                    ),
                                    onTap: () => _openDirect(user),
                                    onLongPress: () => Navigator.push(
                                      context,
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            UserProfileScreen(userId: id),
                                      ),
                                    ),
                                  );
                                }).toList(),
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
                        controller: _titleController,
                        decoration: const InputDecoration(
                          labelText: 'Group name',
                          prefixIcon: Icon(Icons.group_outlined),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Choose friends (${_selectedMembers.length})',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      Expanded(
                        child: _friendsLoading
                            ? const Center(child: CircularProgressIndicator())
                            : _friends.isEmpty
                            ? _message('Add friends before creating a group.')
                            : ListView(
                                children: _friends.map((item) {
                                  final friend = item as Map;
                                  final id = friend['id'] as int;
                                  return CheckboxListTile(
                                    value: _selectedMembers.contains(id),
                                    onChanged: (selected) {
                                      setState(() {
                                        if (selected == true) {
                                          _selectedMembers.add(id);
                                        } else {
                                          _selectedMembers.remove(id);
                                        }
                                      });
                                    },
                                    title: Text(
                                      friend['username']?.toString() ??
                                          'Friend',
                                    ),
                                    secondary: IconButton(
                                      tooltip: 'View profile',
                                      onPressed: () => Navigator.push(
                                        context,
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              UserProfileScreen(userId: id),
                                        ),
                                      ),
                                      icon: const Icon(Icons.person_outline),
                                    ),
                                  );
                                }).toList(),
                              ),
                      ),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _creating ? null : _createGroup,
                          icon: const Icon(Icons.group_add),
                          label: Text(
                            _creating ? 'Creating...' : 'Create group',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _firstLetter(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? '?' : text.substring(0, 1).toUpperCase();
  }
}
