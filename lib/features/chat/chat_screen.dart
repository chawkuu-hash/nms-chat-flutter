import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:audioplayers/audioplayers.dart';

import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:dio/dio.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import 'package:intl/intl.dart';

import '../../core/app_config.dart';
import '../../core/api_client.dart';
import '../../state/app_state.dart';
import '../profile/user_profile_screen.dart';
import 'new_conversation_screen.dart';

String _initial(dynamic value) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? '?' : text.substring(0, 1).toUpperCase();
}

enum _ConversationFilter { all, unread, groups }

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _searchController = TextEditingController();
  List<dynamic> _conversations = [];
  bool _loading = true;
  String? _error;
  String _query = '';
  _ConversationFilter _filter = _ConversationFilter.all;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _load();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 8),
      (_) => _load(silent: true),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await context.read<AppState>().api.get('/conversations');
      if (mounted) {
        setState(() {
          _conversations = List<dynamic>.from(
            data['conversations'] as List? ?? const [],
          );
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (!silent && mounted) setState(() => _error = e.message);
    } finally {
      if (!silent && mounted) setState(() => _loading = false);
    }
  }

  Future<void> _newConversation() async {
    final conversation = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(builder: (_) => const NewConversationScreen()),
    );
    if (conversation == null || !mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => ConversationScreen(
          conversationId: conversation['id'] as int,
          title: conversation['title']?.toString() ?? 'Chat',
          peerId: (conversation['peer'] as Map?)?['id'] as int?,
          avatarUrl: conversation['avatar_url']?.toString(),
        ),
      ),
    );
    await _load();
  }

  List<dynamic> get _visibleConversations {
    final query = _query.trim().toLowerCase();
    return _conversations.where((item) {
      final conversation = item as Map;
      final peer = conversation['peer'] as Map?;
      final title = conversation['type'] == 'group'
          ? conversation['title']
          : peer?['username'];
      final lastMessage = conversation['last_message'] as Map?;
      final searchable = '${title ?? ''} ${_lastMessage(lastMessage)}'
          .toLowerCase();
      final unread = (conversation['unread_count'] as num?)?.toInt() ?? 0;
      final isGroup = conversation['type'] == 'group';
      return (query.isEmpty || searchable.contains(query)) &&
          (_filter != _ConversationFilter.unread || unread > 0) &&
          (_filter != _ConversationFilter.groups || isGroup);
    }).toList();
  }

  int get _totalUnread => _conversations.fold<int>(0, (total, item) {
    final conversation = item as Map;
    return total + ((conversation['unread_count'] as num?)?.toInt() ?? 0);
  });

  Widget _emptyChats() {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 92,
              height: 92,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [colors.primaryContainer, colors.tertiaryContainer],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Icon(Icons.forum_rounded, size: 42, color: colors.primary),
            ),
            const SizedBox(height: 22),
            Text(
              'No conversations yet',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              'Start a conversation and make someone’s day.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: _newConversation,
              icon: const Icon(Icons.edit_rounded),
              label: const Text('Start a chat'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptySearch() {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.search_off_rounded, size: 48, color: colors.outline),
            const SizedBox(height: 14),
            Text(
              'No conversations found',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              'Try another name or change the filter.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  String _lastMessage(Map? message) {
    if (message == null) return 'No messages yet';
    if (message['is_deleted'] == true) return 'Message deleted';
    final content = message['content']?.toString();
    if (content != null && content.isNotEmpty) return content;
    switch (message['message_type']) {
      case 'image':
        return '📷 Photo';
      case 'video':
        return '🎬 Video';
      case 'audio':
        return '🎤 Voice message';
      default:
        return message['file_name']?.toString() ?? 'Attachment';
    }
  }

  String _conversationTime(Map? message) {
    final value = message?['created_at']?.toString();
    final time = value == null ? null : DateTime.tryParse(value);
    if (time == null) return '';
    final local = time.toLocal();
    final now = DateTime.now();
    final sameDay =
        local.year == now.year &&
        local.month == now.month &&
        local.day == now.day;
    return sameDay
        ? DateFormat('h:mm a').format(local)
        : DateFormat('MMM d').format(local);
  }

  Widget _searchField() {
    final colors = Theme.of(context).colorScheme;
    return TextField(
      controller: _searchController,
      onChanged: (value) => setState(() => _query = value),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Search conversations',
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: _query.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                onPressed: () {
                  _searchController.clear();
                  setState(() => _query = '');
                },
                icon: const Icon(Icons.close_rounded),
              ),
        filled: true,
        fillColor: colors.surfaceContainerHigh,
        contentPadding: const EdgeInsets.symmetric(vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  Widget _filterChips() {
    final unread = _totalUnread;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          ChoiceChip(
            label: const Text('All'),
            selected: _filter == _ConversationFilter.all,
            onSelected: (_) =>
                setState(() => _filter = _ConversationFilter.all),
          ),
          const SizedBox(width: 8),
          ChoiceChip(
            label: Text(unread > 0 ? 'Unread · $unread' : 'Unread'),
            selected: _filter == _ConversationFilter.unread,
            onSelected: (_) =>
                setState(() => _filter = _ConversationFilter.unread),
          ),
          const SizedBox(width: 8),
          ChoiceChip(
            label: const Text('Groups'),
            selected: _filter == _ConversationFilter.groups,
            onSelected: (_) =>
                setState(() => _filter = _ConversationFilter.groups),
          ),
        ],
      ),
    );
  }

  Widget _conversationTile(Map<String, dynamic> conversation) {
    final peer = conversation['peer'] as Map?;
    final isGroup = conversation['type'] == 'group';
    final title = isGroup ? conversation['title'] : peer?['username'];
    final last = conversation['last_message'] as Map?;
    final unread = (conversation['unread_count'] as num?)?.toInt() ?? 0;
    final avatar = AppConfig.mediaUrl(conversation['avatar_url']);
    final meId = context.read<AppState>().user?['id'];
    final senderId = (last?['sender_id'] as num?)?.toInt();
    final preview = _lastMessage(last);
    final subtitle = last == null
        ? preview
        : senderId != null && senderId == (meId as num?)?.toInt()
        ? 'You: $preview'
        : preview;
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      child: Material(
        color: unread > 0
            ? colors.primaryContainer.withValues(alpha: .28)
            : colors.surface,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () => Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (_) => ConversationScreen(
                conversationId: conversation['id'] as int,
                title: title?.toString() ?? 'Chat',
                peerId: peer?['id'] as int?,
                avatarUrl: conversation['avatar_url']?.toString(),
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
            child: Row(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: colors.secondaryContainer,
                      backgroundImage: avatar.isEmpty
                          ? null
                          : CachedNetworkImageProvider(avatar),
                      child: avatar.isNotEmpty
                          ? null
                          : isGroup
                          ? Icon(
                              Icons.groups_rounded,
                              color: colors.onSecondaryContainer,
                            )
                          : Text(
                              _initial(title),
                              style: TextStyle(
                                color: colors.onSecondaryContainer,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                    if (unread > 0)
                      Positioned(
                        right: -5,
                        bottom: -4,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 21),
                          height: 21,
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          decoration: BoxDecoration(
                            color: colors.primary,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: colors.surface, width: 2),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            unread > 99 ? '99+' : '$unread',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: colors.onPrimary,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              title?.toString() ?? 'Conversation',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    fontWeight: unread > 0
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                  ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _conversationTime(last),
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: unread > 0
                                      ? colors.primary
                                      : colors.onSurfaceVariant,
                                  fontWeight: unread > 0
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          if (isGroup) ...[
                            Icon(
                              Icons.groups_2_outlined,
                              size: 15,
                              color: colors.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                          ],
                          Expanded(
                            child: Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    color: unread > 0
                                        ? colors.onSurface
                                        : colors.onSurfaceVariant,
                                    fontWeight: unread > 0
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final conversations = _visibleConversations;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Messages'),
            Text(
              _totalUnread > 0
                  ? '${_conversations.length} conversations · $_totalUnread unread'
                  : '${_conversations.length} conversations',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Start a conversation',
            onPressed: _newConversation,
            icon: const Icon(Icons.edit_square),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: _searchField(),
              ),
            ),
            if (!_loading && _error == null && _conversations.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: _filterChips(),
                ),
              ),
            if (_loading)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.cloud_off_rounded,
                          size: 44,
                          color: Theme.of(context).colorScheme.error,
                        ),
                        const SizedBox(height: 12),
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: _load,
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Try again'),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else if (_conversations.isEmpty)
              SliverFillRemaining(hasScrollBody: false, child: _emptyChats())
            else if (conversations.isEmpty)
              SliverFillRemaining(hasScrollBody: false, child: _emptySearch())
            else
              SliverPadding(
                padding: const EdgeInsets.only(bottom: 96),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => _conversationTile(
                      conversations[index] as Map<String, dynamic>,
                    ),
                    childCount: conversations.length,
                  ),
                ),
              ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _newConversation,
        tooltip: 'New message',
        child: const Icon(Icons.edit_square),
      ),
    );
  }
}

class ConversationScreen extends StatefulWidget {
  const ConversationScreen({
    super.key,
    required this.conversationId,
    required this.title,
    this.peerId,
    this.avatarUrl,
  });

  final int conversationId;
  final String title;
  final int? peerId;
  final String? avatarUrl;

  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  final _controller = TextEditingController();
  List<dynamic> _messages = [];
  bool _loading = true;
  bool _sending = false;
  bool _polling = false;
  bool _requestInFlight = false;
  int _peerLastReadId = 0;
  int? _replyToId;
  String? _replyText;
  String? _loadError;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _load();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) => _poll());
  }

  @override
  void dispose() {
    _controller.dispose();
    _pollTimer?.cancel();
    super.dispose();
  }

  void _mergeMessages(Iterable<dynamic> incoming) {
    final byId = <int, Map<String, dynamic>>{};
    for (final item in [..._messages, ...incoming]) {
      final message = Map<String, dynamic>.from(item as Map);
      byId[(message['id'] as num).toInt()] = message;
    }
    final ids = byId.keys.toList()..sort();
    _messages = ids.map((id) => byId[id]!).toList();
  }

  Future<void> _load({bool initial = false, bool silent = false}) async {
    if (_requestInFlight) return;
    _requestInFlight = true;
    if (initial) setState(() => _loading = true);
    try {
      final afterId = _messages.isEmpty
          ? 0
          : (_messages.last as Map)['id'] as int;
      final data = await context.read<AppState>().api.get(
        '/conversations/${widget.conversationId}/messages',
        query: {'after_id': afterId, 'limit': 50, 'mark_read': 1},
      );
      if (!mounted) return;
      setState(() {
        final incoming = List<dynamic>.from(
          data['messages'] as List? ?? const [],
        );
        _mergeMessages(incoming);
        _peerLastReadId = data['peer_last_read_id'] as int? ?? 0;
        _loadError = null;
        final deletedIds = List<dynamic>.from(
          data['deleted_ids'] as List? ?? const [],
        );
        for (final message in _messages) {
          if (deletedIds.contains(message['id'])) {
            message['is_deleted'] = true;
            message['content'] = null;
          }
        }
      });
    } on ApiException catch (e) {
      if (mounted && _messages.isEmpty) {
        setState(() => _loadError = e.message);
      }
      if (mounted && !silent) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      _requestInFlight = false;
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _poll() async {
    if (!mounted || _polling) return;
    _polling = true;
    try {
      await _load(silent: true);
    } finally {
      _polling = false;
    }
  }

  Future<void> _send() async {
    final content = _controller.text.trim();
    if (content.isEmpty || _sending) return;
    _controller.clear();
    setState(() => _sending = true);
    try {
      final data = await context.read<AppState>().api.upload(
        '/conversations/${widget.conversationId}/messages',
        {'content': content, if (_replyToId != null) 'reply_to_id': _replyToId},
      );
      if (!mounted) return;
      setState(() {
        final message = data is Map ? data['message'] : null;
        if (message is Map) _mergeMessages([message]);
        _replyToId = null;
        _replyText = null;
      });
      await _load();
    } on ApiException catch (e) {
      if (mounted && _controller.text.isEmpty) {
        _controller.text = content;
      }
      _showError(e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _attachFile() async {
    try {
      final api = context.read<AppState>().api;
      final result = await FilePicker.pickFiles(type: FileType.any);
      if (result.isEmpty) return;
      final file = result.single;
      final size = await file.length();
      if (size != null && size > 50 * 1024 * 1024) {
        _showError('Files must be 50 MB or smaller.');
        return;
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > 50 * 1024 * 1024) {
        _showError('Files must be 50 MB or smaller.');
        return;
      }
      if (!mounted) return;
      setState(() => _sending = true);
      final filePart = MultipartFile.fromBytes(bytes, filename: file.name);
      final data = await api.upload(
        '/conversations/${widget.conversationId}/messages',
        {'file': filePart, if (_replyToId != null) 'reply_to_id': _replyToId},
      );
      if (!mounted) return;
      setState(() {
        final message = data is Map ? data['message'] : null;
        if (message is Map) _mergeMessages([message]);
        _replyToId = null;
        _replyText = null;
      });
      await _load();
    } on ApiException catch (e) {
      _showError(e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _deleteMessage(Map message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete message?'),
        content: const Text('The message will be removed for everyone.'),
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
      await context.read<AppState>().api.delete(
        '/conversations/${widget.conversationId}/messages/${message['id']}',
      );
      if (!mounted) return;
      setState(() {
        message['is_deleted'] = true;
        message['content'] = null;
        message['file_url'] = null;
        message['file_name'] = null;
        message['duration_sec'] = null;
      });
    } on ApiException catch (e) {
      _showError(e.message);
    }
  }

  Future<void> _openAttachment(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme) {
      _showError('Attachment URL is invalid.');
      return;
    }
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened) _showError('Could not open this attachment.');
    } catch (e) {
      _showError('Could not open this attachment: $e');
    }
  }

  void _showMessageActions(Map message, bool mine) {
    if (message['is_deleted'] == true) return;
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.reply),
              title: const Text('Reply'),
              onTap: () {
                setState(() {
                  _replyToId = message['id'] as int;
                  _replyText =
                      message['content']?.toString() ??
                      message['file_name']?.toString() ??
                      'Attachment';
                });
                Navigator.pop(sheetContext);
              },
            ),
            if (mine || context.read<AppState>().user?['is_admin'] == true)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: const Text('Delete message'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _deleteMessage(message);
                },
              ),
          ],
        ),
      ),
    );
  }

  void _showError(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _insertEmoji(String emoji) {
    final text = _controller.text;
    final selection = _controller.selection;
    final start = selection.start >= 0 ? selection.start : text.length;
    final end = selection.end >= 0 ? selection.end : start;
    _controller.text = text.replaceRange(start, end, emoji);
    _controller.selection = TextSelection.collapsed(
      offset: start + emoji.length,
    );
  }

  Future<void> _openEmojiPicker() async {
    const emojis = [
      '😀',
      '😁',
      '😂',
      '🤣',
      '😃',
      '😄',
      '😅',
      '😆',
      '😉',
      '😊',
      '😍',
      '🥰',
      '😘',
      '😋',
      '😎',
      '🥳',
      '🤩',
      '😇',
      '🙂',
      '🙃',
      '😐',
      '😑',
      '😶',
      '🙄',
      '😮',
      '🤔',
      '🤗',
      '🤭',
      '🤫',
      '🤐',
      '😌',
      '😔',
      '😪',
      '😴',
      '😷',
      '🤒',
      '🤕',
      '🤢',
      '🥵',
      '🥶',
      '😢',
      '😭',
      '😤',
      '😠',
      '😡',
      '🤯',
      '😱',
      '😨',
      '🥺',
      '🤝',
      '👍',
      '👎',
      '👏',
      '🙌',
      '🫶',
      '👋',
      '✌️',
      '🤞',
      '🤟',
      '💪',
      '❤️',
      '🧡',
      '💛',
      '💚',
      '💙',
      '💜',
      '🖤',
      '🤍',
      '🤎',
      '💔',
      '🔥',
      '✨',
      '⭐',
      '🎉',
      '🎊',
      '🎁',
      '💯',
      '✅',
      '❓',
      '❗',
    ];
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: 320,
          child: Column(
            children: [
              const SizedBox(height: 8),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(sheetContext).colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'Emoji',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 8,
                    mainAxisSpacing: 4,
                    crossAxisSpacing: 4,
                  ),
                  itemCount: emojis.length,
                  itemBuilder: (_, index) => InkWell(
                    onTap: () {
                      _insertEmoji(emojis[index]);
                      Navigator.pop(sheetContext);
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Center(
                      child: Text(
                        emojis[index],
                        style: const TextStyle(fontSize: 26),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _messageTime(dynamic value) {
    final parsed = DateTime.tryParse(value?.toString() ?? '');
    if (parsed == null) return '';
    final date = parsed.toLocal();
    final now = DateTime.now();
    final today =
        date.year == now.year && date.month == now.month && date.day == now.day;
    return today
        ? DateFormat.jm().format(date)
        : DateFormat.MMMd().add_jm().format(date);
  }

  void _openPeerProfile() {
    final id = widget.peerId;
    if (id == null) return;
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(builder: (_) => UserProfileScreen(userId: id)),
    );
  }

  Widget _emptyMessages() {
    final colors = Theme.of(context).colorScheme;
    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off_rounded, size: 44, color: colors.error),
              const SizedBox(height: 12),
              Text(_loadError!, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () => _load(initial: true),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 78,
              height: 78,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.primaryContainer,
              ),
              child: Icon(
                Icons.waving_hand_rounded,
                size: 34,
                color: colors.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'No messages yet. Say hello 👋',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 7),
            Text(
              'Your conversation starts with one message.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Widget _messageBubble(Map<String, dynamic> message, dynamic meId) {
    final mine =
        (message['sender_id'] as num?)?.toInt() == (meId as num?)?.toInt();
    final reply = message['reply_to'] as Map?;
    final fileUrl = AppConfig.mediaUrl(message['file_url']);
    final colors = Theme.of(context).colorScheme;
    final foreground = mine ? colors.onPrimaryContainer : colors.onSurface;
    final bubbleColor = mine
        ? colors.primaryContainer
        : colors.surfaceContainerHigh;
    final messageType = message['message_type'];
    final width = MediaQuery.sizeOf(context).width;

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: () => _showMessageActions(message, mine),
        child: Container(
          constraints: BoxConstraints(maxWidth: width * .82),
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: bubbleColor,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(20),
              topRight: const Radius.circular(20),
              bottomLeft: Radius.circular(mine ? 20 : 5),
              bottomRight: Radius.circular(mine ? 5 : 20),
            ),
            boxShadow: [
              BoxShadow(
                color: colors.shadow.withValues(alpha: .05),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!mine && widget.peerId == null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Text(
                    message['sender_name']?.toString() ?? 'Member',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              if (reply != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(10, 7, 8, 7),
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: foreground.withValues(alpha: .08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border(
                      left: BorderSide(
                        color: foreground.withValues(alpha: .7),
                        width: 3,
                      ),
                    ),
                  ),
                  child: Text(
                    '${reply['sender_name'] ?? 'Member'}: ${reply['content'] ?? 'Message deleted'}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: foreground),
                  ),
                ),
              if (message['is_deleted'] == true)
                Text(
                  'Message deleted',
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontStyle: FontStyle.italic,
                  ),
                )
              else ...[
                if (messageType == 'image' && fileUrl.isNotEmpty)
                  GestureDetector(
                    onTap: () => _openAttachment(fileUrl),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: CachedNetworkImage(
                        imageUrl: fileUrl,
                        width: width * .68,
                        height: 220,
                        fit: BoxFit.cover,
                        placeholder: (_, _) => SizedBox(
                          width: width * .68,
                          height: 180,
                          child: const Center(
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                        errorWidget: (_, _, _) => SizedBox(
                          width: width * .68,
                          height: 120,
                          child: const Center(
                            child: Icon(Icons.broken_image_outlined, size: 36),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (messageType == 'audio')
                  _ChatAudioPlayer(
                    url: fileUrl,
                    duration: (message['duration_sec'] as num?)?.toInt(),
                    foreground: foreground,
                  ),
                if (messageType == 'video')
                  fileUrl.isEmpty
                      ? Text(
                          'Video unavailable',
                          style: TextStyle(color: foreground),
                        )
                      : _ChatVideoPlayer(url: fileUrl),
                if (messageType == 'file')
                  InkWell(
                    onTap: fileUrl.isEmpty
                        ? null
                        : () => _openAttachment(fileUrl),
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.attach_file_rounded, color: foreground),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              message['file_name']?.toString() ?? 'File',
                              style: TextStyle(
                                color: foreground,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            Icons.open_in_new_rounded,
                            size: 16,
                            color: foreground,
                          ),
                        ],
                      ),
                    ),
                  ),
                if ((message['content']?.toString() ?? '').isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(
                      top:
                          messageType == 'image' ||
                              messageType == 'video' ||
                              messageType == 'audio' ||
                              messageType == 'file'
                          ? 8
                          : 0,
                    ),
                    child: Text(
                      message['content'].toString(),
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: foreground, height: 1.35),
                    ),
                  ),
              ],
              const SizedBox(height: 5),
              Align(
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _messageTime(message['created_at']),
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: foreground.withValues(alpha: .72)),
                    ),
                    if (mine && message['is_deleted'] != true) ...[
                      const SizedBox(width: 4),
                      Icon(
                        (message['id'] as num).toInt() <= _peerLastReadId
                            ? Icons.done_all_rounded
                            : Icons.done_rounded,
                        size: 15,
                        color: (message['id'] as num).toInt() <= _peerLastReadId
                            ? colors.primary
                            : foreground.withValues(alpha: .72),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _messageComposer() {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          border: Border(
            top: BorderSide(color: colors.outlineVariant.withValues(alpha: .5)),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_replyToId != null)
              Container(
                margin: const EdgeInsets.only(bottom: 9),
                padding: const EdgeInsets.fromLTRB(12, 8, 5, 8),
                decoration: BoxDecoration(
                  color: colors.secondaryContainer.withValues(alpha: .55),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Icon(Icons.reply_rounded, size: 19, color: colors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Replying to ${_replyText ?? 'message'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Cancel reply',
                      onPressed: () => setState(() {
                        _replyToId = null;
                        _replyText = null;
                      }),
                      icon: const Icon(Icons.close_rounded, size: 19),
                    ),
                  ],
                ),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Attach a file',
                  onPressed: _sending ? null : _attachFile,
                  style: IconButton.styleFrom(
                    backgroundColor: colors.surfaceContainerHigh,
                    foregroundColor: colors.onSurfaceVariant,
                  ),
                  icon: const Icon(Icons.add_rounded),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    controller: _controller,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    decoration: InputDecoration(
                      hintText: 'Write a message…',
                      filled: true,
                      fillColor: colors.surface,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 13,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'Choose emoji',
                  onPressed: _openEmojiPicker,
                  style: IconButton.styleFrom(foregroundColor: colors.primary),
                  icon: const Icon(Icons.emoji_emotions_outlined),
                ),
                const SizedBox(width: 2),
                IconButton.filled(
                  tooltip: 'Send message',
                  onPressed: _sending ? null : _send,
                  icon: _sending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.arrow_upward_rounded),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AppState>().user;
    final meId = me?['id'];
    final colors = Theme.of(context).colorScheme;
    final avatar = AppConfig.mediaUrl(widget.avatarUrl);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: InkWell(
          onTap: _openPeerProfile,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: colors.secondaryContainer,
                  backgroundImage: avatar.isEmpty
                      ? null
                      : CachedNetworkImageProvider(avatar),
                  child: avatar.isEmpty
                      ? Text(
                          _initial(widget.title),
                          style: TextStyle(
                            color: colors.onSecondaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        widget.peerId == null
                            ? 'Group conversation'
                            : 'Direct message · View profile',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(color: colors.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          if (widget.peerId != null)
            IconButton(
              tooltip: 'View profile',
              onPressed: _openPeerProfile,
              icon: const Icon(Icons.person_outline_rounded),
            ),
        ],
      ),
      body: Container(
        color: colors.surface,
        child: Column(
          children: [
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _messages.isEmpty
                  ? _emptyMessages()
                  : ListView.builder(
                      reverse: true,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 18),
                      itemCount: _messages.length,
                      itemBuilder: (_, index) => _messageBubble(
                        _messages[_messages.length - 1 - index]
                            as Map<String, dynamic>,
                        meId,
                      ),
                    ),
            ),
            _messageComposer(),
          ],
        ),
      ),
    );
  }
}

class _ChatAudioPlayer extends StatefulWidget {
  const _ChatAudioPlayer({required this.url, this.duration, this.foreground});

  final String url;
  final int? duration;
  final Color? foreground;

  @override
  State<_ChatAudioPlayer> createState() => _ChatAudioPlayerState();
}

class _ChatAudioPlayerState extends State<_ChatAudioPlayer> {
  final AudioPlayer _player = AudioPlayer();
  bool _playing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = false);
    });
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (widget.url.isEmpty) {
      setState(() => _error = 'Audio is unavailable.');
      return;
    }
    try {
      if (_playing) {
        await _player.pause();
        if (mounted) setState(() => _playing = false);
      } else {
        await _player.play(UrlSource(widget.url));
        if (mounted) setState(() => _playing = true);
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not play audio: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final duration = widget.duration;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: _toggle,
          color: widget.foreground,
          icon: Icon(_playing ? Icons.pause_circle : Icons.play_circle),
        ),
        Text(
          _error ??
              (duration == null
                  ? 'Voice message'
                  : 'Voice message · ${duration}s'),
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: widget.foreground),
        ),
      ],
    );
  }
}

class _ChatVideoPlayer extends StatefulWidget {
  const _ChatVideoPlayer({required this.url});
  final String url;

  @override
  State<_ChatVideoPlayer> createState() => _ChatVideoPlayerState();
}

class _ChatVideoPlayerState extends State<_ChatVideoPlayer> {
  late final VideoPlayerController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    _controller
        .initialize()
        .then((_) {
          if (mounted) setState(() {});
        })
        .catchError((Object error) {
          if (mounted) setState(() => _error = 'Unable to load video.');
        });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    try {
      if (_controller.value.isPlaying) {
        await _controller.pause();
      } else {
        await _controller.play();
      }
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not play video: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Text(_error!, style: Theme.of(context).textTheme.bodySmall);
    }
    if (!_controller.value.isInitialized) {
      return const SizedBox(
        width: 200,
        height: 120,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return SizedBox(
      width: 240,
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: _controller.value.aspectRatio,
            child: VideoPlayer(_controller),
          ),
          IconButton(
            onPressed: _toggle,
            icon: Icon(
              _controller.value.isPlaying
                  ? Icons.pause_circle
                  : Icons.play_circle,
            ),
          ),
        ],
      ),
    );
  }
}
