class AppConfig {
  static const apiBaseUrl = String.fromEnvironment(
    'NMS_API_BASE',
    defaultValue: 'https://fgk.ije.mybluehost.me/image/nms/api',
  );
  static const mediaBaseUrl = String.fromEnvironment(
    'NMS_MEDIA_BASE',
    defaultValue: 'https://fgk.ije.mybluehost.me/image/nms',
  );

  static String mediaUrl(dynamic value) {
    final url = value?.toString();
    if (url == null || url.isEmpty) return '';
    if (url.startsWith('http://') || url.startsWith('https://')) return url;
    return '$mediaBaseUrl/${url.replaceFirst(RegExp(r'^/+'), '')}';
  }
}
