import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:audioplayers/audioplayers.dart';

import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:dio/dio.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../../core/app_config.dart';
import '../../core/api_client.dart';
import '../../state/app_state.dart';
import '../profile/user_profile_screen.dart';
import 'new_conversation_screen.dart';

String _initial(dynamic value) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? '?' : text.substring(0, 1).toUpperCase();
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  List<dynamic> _conversations = [];
  bool _loading = true;
  String? _error;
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
        ),
      ),
    );
    await _load();
  }

  Widget _emptyChats() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 100),
        Icon(
          Icons.forum_outlined,
          size: 56,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(height: 12),
        Center(
          child: Text(
            'No conversations yet',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        const SizedBox(height: 6),
        const Center(child: Text('Find a friend and say hello 👋')),
        const SizedBox(height: 16),
        Center(
          child: FilledButton.icon(
            onPressed: _newConversation,
            icon: const Icon(Icons.edit_square),
            label: const Text('Start a chat'),
          ),
        ),
      ],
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chats'),
        actions: [
          IconButton(
            tooltip: 'Find people and start a chat',
            onPressed: _newConversation,
            icon: const Icon(Icons.edit_square),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? ListView(children: [Center(child: Text(_error!))])
            : _conversations.isEmpty
            ? _emptyChats()
            : ListView.separated(
                itemCount: _conversations.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, index) {
                  final conversation =
                      _conversations[index] as Map<String, dynamic>;
                  final peer = conversation['peer'] as Map?;
                  final title = conversation['type'] == 'group'
                      ? conversation['title']
                      : peer?['username'];
                  final unread = conversation['unread_count'] as int? ?? 0;
                  final last = conversation['last_message'] as Map?;
                  final avatar = AppConfig.mediaUrl(conversation['avatar_url']);
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundImage: avatar.isEmpty
                          ? null
                          : CachedNetworkImageProvider(avatar),
                      child: avatar.isEmpty ? Text(_initial(title)) : null,
                    ),
                    title: Text(title?.toString() ?? 'Conversation'),
                    subtitle: Text(_lastMessage(last), maxLines: 1),
                    trailing: unread > 0
                        ? CircleAvatar(
                            radius: 12,
                            child: Text(
                              '$unread',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                            ),
                          )
                        : null,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ConversationScreen(
                          conversationId: conversation['id'] as int,
                          title: title?.toString() ?? 'Chat',
                          peerId: peer?['id'] as int?,
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _newConversation,
        tooltip: 'Start a chat',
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
  });

  final int conversationId;
  final String title;
  final int? peerId;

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

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AppState>().user;
    final meId = me?['id'];
    return Scaffold(
      appBar: AppBar(
        title: GestureDetector(
          onTap: widget.peerId == null
              ? null
              : () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => UserProfileScreen(userId: widget.peerId!),
                  ),
                ),
          child: Text(widget.title),
        ),
        actions: [
          if (widget.peerId != null)
            IconButton(
              tooltip: 'View profile',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => UserProfileScreen(userId: widget.peerId!),
                ),
              ),
              icon: const Icon(Icons.person_outline),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: _loadError == null
                          ? const Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.waving_hand_outlined, size: 48),
                                SizedBox(height: 12),
                                Text('No messages yet. Say hello 👋'),
                              ],
                            )
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(_loadError!),
                                TextButton(
                                  onPressed: () => _load(initial: true),
                                  child: const Text('Retry'),
                                ),
                              ],
                            ),
                    ),
                  )
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(12),
                    itemCount: _messages.length,
                    itemBuilder: (_, index) {
                      final message =
                          _messages[_messages.length - 1 - index]
                              as Map<String, dynamic>;
                      final mine =
                          (message['sender_id'] as num?)?.toInt() ==
                          (meId as num?)?.toInt();
                      final reply = message['reply_to'] as Map?;
                      final fileUrl = AppConfig.mediaUrl(message['file_url']);
                      return Align(
                        alignment: mine
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: GestureDetector(
                          onLongPress: () => _showMessageActions(message, mine),
                          child: Container(
                            constraints: const BoxConstraints(maxWidth: 300),
                            margin: const EdgeInsets.symmetric(vertical: 3),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: mine
                                  ? Theme.of(context)
                                        .colorScheme
                                        .primaryContainer
                                  : Theme.of(context)
                                        .colorScheme
                                        .surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (!mine)
                                  Text(
                                    message['sender_name']?.toString() ?? '',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall,
                                  ),
                                if (reply != null)
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(6),
                                    margin: const EdgeInsets.only(bottom: 6),
                                    decoration: BoxDecoration(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .surface
                                          .withValues(alpha: .5),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      '${reply['sender_name'] ?? 'User'}: ${reply['content'] ?? 'Message deleted'}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                if (message['is_deleted'] == true)
                                  const Text(
                                    'Message deleted',
                                    style: TextStyle(
                                      fontStyle: FontStyle.italic,
                                    ),
                                  )
                                else ...[
                                  if (message['message_type'] == 'image' &&
                                      fileUrl.isNotEmpty)
                                    GestureDetector(
                                      onTap: () => _openAttachment(fileUrl),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: CachedNetworkImage(
                                          imageUrl: fileUrl,
                                          width: 240,
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                                    )
                                  else if (message['message_type'] == 'audio')
                                    _ChatAudioPlayer(
                                      url: fileUrl,
                                      duration: message['duration_sec'] as int?,
                                    )
                                  else if (message['message_type'] == 'video')
                                    _ChatVideoPlayer(url: fileUrl)
                                  else if (message['message_type'] == 'file')
                                    InkWell(
                                      onTap: fileUrl.isEmpty
                                          ? null
                                          : () => _openAttachment(fileUrl),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.attach_file),
                                          Flexible(
                                            child: Text(
                                              message['file_name']
                                                      ?.toString() ??
                                                  'File',
                                            ),
                                          ),
                                          const Icon(
                                            Icons.open_in_new,
                                            size: 16,
                                          ),
                                        ],
                                      ),
                                    ),
                                  if ((message['content']?.toString() ?? '')
                                      .isNotEmpty)
                                    Text(message['content'].toString()),
                                ],
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      message['created_at']?.toString() ?? '',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall,
                                    ),
                                    if (mine && message['is_deleted'] != true)
                                      Padding(
                                        padding: const EdgeInsets.only(left: 4),
                                        child: Icon(
                                          (message['id'] as int) <=
                                                  _peerLastReadId
                                              ? Icons.done_all
                                              : Icons.done,
                                          size: 14,
                                          color:
                                              (message['id'] as int) <=
                                                  _peerLastReadId
                                              ? Colors.blue
                                              : null,
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_replyToId != null)
                    ListTile(
                      dense: true,
                      title: Text(
                        'Replying to: ${_replyText ?? ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        onPressed: () => setState(() {
                          _replyToId = null;
                          _replyText = null;
                        }),
                        icon: const Icon(Icons.close),
                      ),
                    ),
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Attach file or photo',
                        onPressed: _sending ? null : _attachFile,
                        icon: const Icon(Icons.attach_file),
                      ),
                      IconButton(
                        tooltip: 'Emoji',
                        onPressed: _openEmojiPicker,
                        icon: const Icon(Icons.emoji_emotions_outlined),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _controller,
                          textInputAction: TextInputAction.send,
                          decoration: const InputDecoration(
                            hintText: 'Message',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          onSubmitted: (_) => _send(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        onPressed: _sending ? null : _send,
                        icon: _sending
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.send),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatAudioPlayer extends StatefulWidget {
  const _ChatAudioPlayer({required this.url, this.duration});

  final String url;
  final int? duration;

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
          icon: Icon(_playing ? Icons.pause_circle : Icons.play_circle),
        ),
        Text(
          _error ??
              (duration == null
                  ? 'Voice message'
                  : 'Voice message · ${duration}s'),
          style: Theme.of(context).textTheme.bodySmall,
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
