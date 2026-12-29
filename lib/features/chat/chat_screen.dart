import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../state/app_state.dart';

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
      final data = await context.read<AppState>().api.get('/conversations');
      setState(
        () => _conversations = List<dynamic>.from(
          data['conversations'] as List? ?? const [],
        ),
      );
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chats')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? ListView(children: [Center(child: Text(_error!))])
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
                  return ListTile(
                    leading: CircleAvatar(child: Text(_initial(title))),
                    title: Text(title?.toString() ?? 'Conversation'),
                    subtitle: Text(
                      last?['content']?.toString() ??
                          last?['file_name']?.toString() ??
                          'No messages',
                    ),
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
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class ConversationScreen extends StatefulWidget {
  const ConversationScreen({
    super.key,
    required this.conversationId,
    required this.title,
  });

  final int conversationId;
  final String title;

  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  final _controller = TextEditingController();
  List<dynamic> _messages = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<AppState>().api.get(
        '/conversations/${widget.conversationId}/messages',
        query: {'after_id': 0, 'limit': 50, 'mark_read': 1},
      );
      if (!mounted) return;
      setState(
        () => _messages = List<dynamic>.from(
          data['messages'] as List? ?? const [],
        ),
      );
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final content = _controller.text.trim();
    if (content.isEmpty) return;
    _controller.clear();
    try {
      await context.read<AppState>().api.post(
        '/conversations/${widget.conversationId}/messages',
        data: {'content': content},
      );
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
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
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(12),
                    itemCount: _messages.length,
                    itemBuilder: (_, index) {
                      final message =
                          _messages[_messages.length - 1 - index]
                              as Map<String, dynamic>;
                      final mine = message['sender_id'] == meId;
                      return Align(
                        alignment: mine
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 3),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: mine
                                ? Theme.of(context).colorScheme.primaryContainer
                                : Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            message['is_deleted'] == true
                                ? 'Message deleted'
                                : message['content']?.toString() ??
                                      message['file_name']?.toString() ??
                                      '',
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Emoji',
                    onPressed: _openEmojiPicker,
                    icon: const Icon(Icons.emoji_emotions_outlined),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _controller,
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
                    onPressed: _send,
                    icon: const Icon(Icons.send),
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
