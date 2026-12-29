# nmsflutter

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
# NMS Social

A Flutter mobile client for the NMS PHP/SQLite REST API.

## API configuration

The default deployment is configured in `lib/core/app_config.dart`.

Use another server at compile time:

```powershell
flutter run --dart-define=NMS_API_BASE=https://example.com/nms/api --dart-define=NMS_MEDIA_BASE=https://example.com/nms
```

## Run

```powershell
cd nmsflutter
flutter pub get
flutter run
```

## Android permissions

The Android manifest must include Internet, camera, microphone, and media
permissions for posts, stories, voice messages, and WebRTC calls.
