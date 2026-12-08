# tomayaken_app

A new Flutter project.

## 避難所マップ

アプリ起動後、現在地を中心にOpenStreetMapまたは国土地理院地図を表示し、
`GET /api/v1/shelters` で取得した避難所をピン表示します。ピンを選択すると
`GET /api/v1/shelters/{shelterId}` から詳細を取得してカードに表示します。

APIの接続先は`--dart-define=API_BASE_URL=<URL>`で指定できます。未指定時は
バックエンドstaging環境
`https://tomayaken-backend-staging.fuyu28.workers.dev/api/v1`を使用します。

地図タイルの利用時は各提供元の利用規約を確認してください。

## 利用者登録

初回起動時にUUID v4を生成して端末へ保存し、入力された名前を
`PUT /api/v1/users/{userId}` へ送信します。登録に成功すると初回アンケートへ
遷移します。UUIDは`shared_preferences`に、バックエンドから返される端末トークンは
セキュアストレージに保存し、次回以降の名前更新に使用します。

端末トークンを保存していれば、次の起動からは利用者登録を飛ばして避難所マップを
表示します。

## 利用者APIの呼び方（端末トークン）

利用者API（チェックイン、`/me/household` など）には、登録で受け取った端末トークンを
`Authorization: Bearer <token>` で付けます。各サービスでヘッダーを付けず、
`UserSession.client()` が返す `http.Client` を受け取って使ってください。

```dart
final service = CheckinService(client: session.client());
```

- `UserSession`（`lib/services/user_session.dart`）が、利用者IDと端末トークンを持ちます。
  `client()` は `AuthenticatedClient`（`lib/services/authenticated_client.dart`）で、
  すべてのリクエストにトークンを付けます。
- トークンを付けたのに 401 が返ったら、トークンが使えなくなった（サーバーの DB を作り直した
  など）として、新しい利用者IDに切り替え、利用者登録の画面に戻します。世帯やチェックインは
  引き継げません。
- テストでは `session.client(inner: MockClient(...))` で HTTP を差し替えられます。

APIの接続先は`--dart-define=API_BASE_URL=<URL>`で指定できます。未指定時は
バックエンドstaging環境
`https://tomayaken-backend-staging.fuyu28.workers.dev/api/v1`を使用します。
`API_BASE_URL`にはorigin形式（例: `https://api.example.com`）または
`/api/v1`を含むベースURLを指定できます。

```shell
flutter run --dart-define=API_BASE_URL=https://api.example.com
```

避難所データには少なくとも`id`（または`shelterId`）、`name`（または
`shelterName`）、`latitude`、`longitude`が必要です。混雑状況は`crowding`、
`congestion`、`status`のいずれか、距離は`distanceMeters`または`distance`を
利用できます。

## Flutter の版

`mise.toml` に Flutter の版（3.41.9）を書いています。[mise](https://mise.jdx.dev) を使っているなら
`mise install` で入り、`mise exec -- flutter test` などで使えます。3.47 以降では
`package:flutter/material.dart` が非推奨になり、`flutter analyze` で info が出ます。

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
