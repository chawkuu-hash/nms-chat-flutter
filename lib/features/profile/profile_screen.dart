import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/app_config.dart';
import '../../state/app_state.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _password = TextEditingController();
  final _newPassword = TextEditingController();
  bool _uploadingAvatar = false;

  @override
  void dispose() {
    _password.dispose();
    _newPassword.dispose();
    super.dispose();
  }

  Future<void> _editProfile(Map<String, dynamic> user) async {
    final result = await showModalBottomSheet<_ProfileDraft>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _EditProfileSheet(user: user),
    );
    if (result == null || !mounted) return;
    try {
      final state = context.read<AppState>();
      final data = await state.api.post(
        '/users/profile',
        data: {'username': result.username, 'bio': result.bio},
      );
      if (!mounted) return;
      state.updateUser(Map<String, dynamic>.from(data['user'] as Map));
      _showMessage('Profile updated');
    } on ApiException catch (e) {
      _showMessage(e.message);
    }
  }

  Future<void> _pickAvatar() async {
    try {
      final state = context.read<AppState>();
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 88,
        maxWidth: 1200,
      );
      if (image == null || !mounted) return;
      final bytes = await image.readAsBytes();
      if (bytes.length > 50 * 1024 * 1024) {
        _showMessage('Image must be 50 MB or smaller.');
        return;
      }
      if (!mounted) return;
      setState(() => _uploadingAvatar = true);
      final data = await state.api.upload('/users/avatar', {
        'avatar': MultipartFile.fromBytes(bytes, filename: image.name),
      });
      if (mounted) {
        state.updateUser(Map<String, dynamic>.from(data['user'] as Map));
        _showMessage('Profile photo updated');
      }
    } on ApiException catch (e) {
      _showMessage(e.message);
    } catch (e) {
      _showMessage('Could not update photo: $e');
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Future<void> _changePassword() async {
    try {
      await context.read<AppState>().api.post(
        '/auth/change-password',
        data: {
          'current_password': _password.text,
          'new_password': _newPassword.text,
        },
      );
      if (mounted) {
        Navigator.pop(context);
        _showMessage('Password changed');
      }
    } on ApiException catch (e) {
      _showMessage(e.message);
    }
  }

  void _passwordDialog() {
    _password.clear();
    _newPassword.clear();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Change password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Current password'),
            ),
            TextField(
              controller: _newPassword,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'New password'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(onPressed: _changePassword, child: const Text('Change')),
        ],
      ),
    );
  }

  void _showMessage(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AppState>().user ?? const {};
    final avatar = AppConfig.mediaUrl(user['avatar_url']);
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: Stack(
              children: [
                CircleAvatar(
                  radius: 52,
                  backgroundImage: avatar.isEmpty
                      ? null
                      : CachedNetworkImageProvider(avatar),
                  child: avatar.isEmpty
                      ? const Icon(Icons.person, size: 48)
                      : null,
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: IconButton.filled(
                    tooltip: 'Change profile photo',
                    onPressed: _uploadingAvatar ? null : _pickAvatar,
                    icon: _uploadingAvatar
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.camera_alt),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            user['username']?.toString() ?? '',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          Text(user['phone']?.toString() ?? '', textAlign: TextAlign.center),
          if ((user['bio']?.toString() ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(user['bio'].toString(), textAlign: TextAlign.center),
          ],
          const SizedBox(height: 16),
          Center(
            child: OutlinedButton.icon(
              onPressed: () => _editProfile(Map<String, dynamic>.from(user)),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit profile'),
            ),
          ),
          const SizedBox(height: 12),
          ListTile(
            leading: const Icon(Icons.lock_outline),
            title: const Text('Change password'),
            onTap: _passwordDialog,
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Text(
              'Appearance',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: ThemeMode.system,
                label: Text('System'),
                icon: Icon(Icons.phone_android),
              ),
              ButtonSegment(
                value: ThemeMode.light,
                label: Text('Light'),
                icon: Icon(Icons.light_mode),
              ),
              ButtonSegment(
                value: ThemeMode.dark,
                label: Text('Dark'),
                icon: Icon(Icons.dark_mode),
              ),
            ],
            selected: {context.watch<AppState>().themeMode},
            onSelectionChanged: (values) =>
                context.read<AppState>().setThemeMode(values.first),
          ),
          if (user['is_admin'] == true)
            const ListTile(
              leading: Icon(Icons.admin_panel_settings),
              title: Text('Administrator account'),
            ),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Logout'),
            onTap: () => context.read<AppState>().logout(),
          ),
        ],
      ),
    );
  }
}

class _ProfileDraft {
  const _ProfileDraft({required this.username, required this.bio});
  final String username;
  final String bio;
}

class _EditProfileSheet extends StatefulWidget {
  const _EditProfileSheet({required this.user});
  final Map<String, dynamic> user;

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  late final _username = TextEditingController(
    text: widget.user['username']?.toString() ?? '',
  );
  late final _bio = TextEditingController(
    text: widget.user['bio']?.toString() ?? '',
  );

  @override
  void dispose() {
    _username.dispose();
    _bio.dispose();
    super.dispose();
  }

  void _save() {
    if (_username.text.trim().isEmpty) return;
    Navigator.pop(
      context,
      _ProfileDraft(username: _username.text.trim(), bio: _bio.text.trim()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Edit profile', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(
            controller: _username,
            maxLength: 60,
            decoration: const InputDecoration(
              labelText: 'Username',
              border: OutlineInputBorder(),
            ),
          ),
          TextField(
            controller: _bio,
            maxLength: 300,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Bio',
              border: OutlineInputBorder(),
            ),
          ),
          FilledButton(onPressed: _save, child: const Text('Save changes')),
        ],
      ),
    );
  }
}
