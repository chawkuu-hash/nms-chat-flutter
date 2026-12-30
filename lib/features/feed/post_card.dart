import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/app_config.dart';

class PostCard extends StatelessWidget {
  const PostCard({
    super.key,
    required this.post,
    required this.onLike,
    required this.onComment,
    required this.onAuthorTap,
    this.onDelete,
    this.onLikeLoading = false,
  });

  final Map<String, dynamic> post;
  final VoidCallback onLike;
  final VoidCallback onComment;
  final VoidCallback onAuthorTap;
  final VoidCallback? onDelete;
  final bool onLikeLoading;

  String _date(dynamic value) {
    final parsed = DateTime.tryParse(value?.toString() ?? '');
    if (parsed == null) return '';
    return DateFormat('MMM d · h:mm a').format(parsed.toLocal());
  }

  @override
  Widget build(BuildContext context) {
    final image = AppConfig.mediaUrl(post['image_url']);
    final avatar = AppConfig.mediaUrl(post['avatar_url']);
    final liked = post['liked_by_me'] == true;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: CircleAvatar(
              backgroundImage: avatar.isEmpty
                  ? null
                  : CachedNetworkImageProvider(avatar),
              child: avatar.isEmpty ? const Icon(Icons.person_outline) : null,
            ),
            title: Text(
              post['username']?.toString() ?? 'User',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(_date(post['created_at'])),
            onTap: onAuthorTap,
            trailing: onDelete == null
                ? null
                : IconButton(
                    tooltip: 'Delete post',
                    onPressed: onDelete,
                    icon: const Icon(Icons.more_horiz),
                  ),
          ),
          if ((post['content']?.toString() ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(post['content'].toString()),
            ),
          if (image.isNotEmpty)
            CachedNetworkImage(
              imageUrl: image,
              width: double.infinity,
              fit: BoxFit.cover,
              placeholder: (_, _) => const SizedBox(
                height: 220,
                child: Center(child: CircularProgressIndicator()),
              ),
              errorWidget: (_, _, _) => const SizedBox(
                height: 120,
                child: Center(child: Icon(Icons.broken_image_outlined)),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                IconButton(
                  tooltip: liked ? 'Unlike' : 'Like',
                  onPressed: onLikeLoading ? null : onLike,
                  icon: onLikeLoading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          liked ? Icons.favorite : Icons.favorite_border,
                          color: liked ? Colors.red : null,
                        ),
                ),
                Text('${post['like_count'] ?? 0}'),
                const SizedBox(width: 12),
                TextButton.icon(
                  onPressed: onComment,
                  icon: const Icon(Icons.chat_bubble_outline),
                  label: Text('${post['comment_count'] ?? 0}'),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Comment',
                  onPressed: onComment,
                  icon: const Icon(Icons.mode_comment_outlined),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
