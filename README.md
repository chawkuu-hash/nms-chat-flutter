# NMS Social

A Flutter mobile client for the NMS PHP/SQLite REST API.

## Features

- Sign in and registration with secure token storage
- Search people, view profiles, send/respond to friend requests, and manage friends
- Start direct and group chats; send text and attachments, reply to and delete messages
- Browse and create text/photo posts, like posts, and manage comments
- Create and view 24-hour text, image, and video stories
- Edit your profile and avatar; choose system, light, or dark appearance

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

## Android release

The release build uses the local signing configuration in
`android/key.properties`. Never commit signing properties or the keystore.
