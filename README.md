# tomayaken_app

## VS Codeでの起動

各メンバーがFlutter SDKをインストールし、`flutter --version`を実行できるようPATHを設定してください。
SDKの保存場所は各自のVS Codeユーザー設定で指定することもできます。個人の絶対パスはリポジトリに記載しません。
このフォルダをVS Codeで開き、Dockerのバックエンドを起動した状態でF5を押します。
起動設定の`toolArgs`に`--dart-define=API_BASE_URL=...`を指定し、環境に合う接続先を設定してください。
起動前のライブラリ取得も各自のPATHのFlutterを使います。Windows以外では`flutter`、Windowsでは`flutter.bat`を実行します。

## 近くの避難所

### 避難所掲示板

避難所マップと掲示板は、画面下部の「マップ」「掲示板」タブで切り替えます。
マップ上で避難所を選ぶと、その避難所のお知らせを掲示板タブに表示します。
地図上の避難所カードにある「この避難所のお知らせ」からも切り替えられます。
到着確認画面の「この避難所の掲示板を見る」から開いた場合は、確認中の避難所を選択した状態で
掲示板タブを開きます。避難所が未選択なら、マップで選ぶよう案内します。

掲示板は避難所ごとの読み取り専用のお知らせ一覧で、タイトル・本文・掲載日時・重要度・掲載期限を表示します。
一覧を開いたときとアプリ復帰時に取得し、掲示板を表示中は約60秒ごとに更新します。
バックグラウンドでは定期更新を止めます。通信に失敗しても取得済みのお知らせは残し、再読み込みできます。
アプリ終了中のプッシュ通知は未実装です。

アプリは認証付きで `GET /api/v1/shelters/{shelterId}/announcements` を呼び、
`{"items":[{"id":"...","title":"...","body":"...","publishedAt":"ISO-8601","expiresAt":"ISO-8601","priority":"important"}]}`
形式の応答を想定します。`expiresAt` と `priority` は省略可能で、重要度は
`priority: "important"` / `"urgent"` または `isImportant: true` で表示します。
このエンドポイントは現在の OpenAPI 仕様にはないため、バックエンドへの追加が必要です。
管理者による投稿・編集・削除は避難者向けアプリには含めず、管理者向けの別画面/APIで行います。

### 避難所への到着確認

- 一覧の「到着確認」から対象避難所を選ぶと、その画面の表示中だけ現在地を継続監視します。
- APIの避難所座標と最新の端末位置から直線距離を再計算します。一覧取得時の距離は到着判定に流用しません。
- 初期しきい値は **100m以内（境界を含む）**。範囲外はチェックインを無効にし、到着判定範囲までの残り距離を表示します。
- 範囲内に入るとチェックインボタンが有効になり、範囲外に出ると再び無効になります。
- 位置情報が30秒より古い・取得できない・精度が50mより悪い場合は無効にします。
  静止中に監視通知が届かない場合にも15秒ごとに再取得し、到着判定を更新します。
  停止中は「現在地を再取得」で再開できます。背景移行時に監視を停止し、復帰時に取り直します。
- 最初に取れた位置の精度が50mより悪い場合は、最長8秒測位を続け、最も精度の良い位置を使います。
- 一時的に粗い位置が届いても、30秒以内に取れた精度の良い位置があればそちらで判定します。
- 押下時は現在地をもう一度取得して判定します。取得した位置が粗い場合は、上記の30秒以内の位置を使います。
- 画面を開くと`GET /api/v1/me/checkins`で世帯メンバーの滞在先を取得し、この避難所にいない人を全員選んだ状態にします。
- 「チェックイン」で、選んだ人をまとめて`POST /api/v1/shelters/{shelterId}/checkins`へ送ります。
  別の避難所に滞在中の人がいれば移動してよいか確認し、滞在先をチェックアウトしてからチェックインします。
- 「チェックアウト」は1人ずつ`POST /api/v1/checkins/{checkinId}/checkout`を呼びます。
- しきい値は`ArrivalPolicy.thresholdMeters`にまとめており、50mなどへ変更できます。

手動確認：Chrome開発者ツールのSensorsで現在地を対象避難所の緯度・経度に変更するか、
Androidエミュレーターの位置情報を変更します。範囲外→範囲内→範囲外の順に動かして
ボタンが無効→有効→無効になることを確認してください。ブラウザーはPC由来のGPS精度が
不足することがあるため、その場合はエミュレーターまたは実機で確認します。
チェックインを押すと接続先のサーバーに登録されます。手動確認は開発用の環境で行ってください。

起動後はスプラッシュ、利用者登録、アンケートの順に表示します。アンケート表示中に災害情報を監視し、災害対応中に「避難所一覧」ボタンを押すと、現在地を取得して避難所を距離順に表示します。
アンケート送信後は地図を開きます。近隣避難所一覧の取得は「避難所一覧」ボタンから行います。
アンケート内容のサーバー送信は既存どおり未実装です。
位置情報は一覧取得時と到着確認画面の表示中、同意した場合の定期送信（後述）に使用します。拒否時は案内ダイアログを表示し、再取得できます。
Chromeではサイトの位置情報を許可してください（HTTPSまたはlocalhostが必要）。

### 災害開始の検知

- 利用者登録後にアンケート画面を開くと、`GET /api/v1/disasters/active`を確認します。
- アプリ表示中は、応答完了から30秒後に次の確認を行います。バックグラウンドでは停止し、復帰時に再確認します。
- `{"disaster": null}`ならGPS取得も避難所APIへの通信も行いません。
- `disaster.status == "active"`を検知したら「避難所一覧」ボタンを表示します。自動遷移やGPS取得は行いません。
- ボタンを押したときだけ一覧を開き、GPSを取得します。一覧から戻った場合もボタンから再表示できます。
- 災害が終了したら、その災害の一覧と案内ダイアログを閉じます。新しい災害IDは再び自動検知します。
- 通信失敗を災害開始・終了として扱いません。災害の確認処理だけで位置情報の取得は開始しません。
- **アプリ終了中の通知・バックグラウンドでの自動取得は未実装**です。
  OpenAPIにプッシュ通知やリアルタイム購読の仕様がないため、表示中の定期確認で対応しています。

### 到着予測のための位置情報送信

- 災害対応中は、災害情報の下に「到着予測のために現在地を送る」を表示します。ONにすると説明を表示し、
  同意した場合だけ送信します。同意は端末に保存し、利用者IDが変わったら取り直します。
- 次をすべて満たす間、約2分おきに測位し、`POST /api/v1/me/locations`へ送ります。
  - 対応中の災害がある / 本人が未チェックイン / 同意がON / アプリを表示している
- 送信を始める前に`GET /api/v1/me/checkins`で本人の滞在状態を確認します。滞在中なら測位しません。
- 本人が滞在中と分かったときや、応答が`{"tracking": false}`のときは送信を止めます。このアプリで
  チェックイン・チェックアウトを操作したとき、アプリに復帰したとき、同意をONにし直したとき、
  別の災害が始まったときに確認し直します。
- 送れなかった点はメモリに残し、次の送信でまとめて送ります（直近60分・最大100件）。
  アプリを終了すると残っていた点は消えます。
- 定期送信の途中では位置情報の許可を求めません。許可がなければ欄に案内を表示します。
- 行き先の申告（`declaredShelterId`）とバックグラウンドでの送信は未実装です。
- 送信の処理は`LocationTracker`（`lib/services/location_tracker.dart`）にまとめています。

### API接続（OpenAPI対応済み・実サーバーの疎通は未確認）

すべてのAPIは`API_BASE_URL`を接続先設定として共通で使います。未設定または不正な値の場合は
通信せず、設定エラーとして扱います。ローカル開発・本番で値を切り替えてください。

```sh
# ローカル（開発PCのLAN IPに置き換える）
flutter run -d chrome --dart-define=API_BASE_URL=http://192.168.1.10:3000

# 本番（API GatewayのURLに置き換える）
flutter run -d chrome --dart-define=API_BASE_URL=https://YOUR_API_HOST
```

Androidエミュレーターから開発PCへ接続する場合は、通常`localhost`ではなく
`http://10.0.2.2:3000`を指定します。VS Codeから実行する場合は、起動設定の`toolArgs`に
`"--dart-define=API_BASE_URL=http://192.168.1.10:3000"`のように指定してください。
Webで別ホストに接続する場合は、API側でアプリのオリジンに対するCORS設定が必要です。

2026-11-17に共有された[OpenAPI仕様](https://www.openapiviewer.com/view/2026-11-17T04-34-40-553Z--11d35c7c9c7c95adfdd83d6f38f473f1d5801cd6350dd0e80a14884b24f9df88--openapi-json)に準拠しています。
`API_BASE_URL`にはorigin形式（例: `https://api.example.com`）または
`/api/v1`を含むベースURL（例: `https://api.example.com/api/v1`）を指定できます。
`/api/v1`はAPIクライアントが重複しないように補完します。
Android/iOSの平文HTTP許可は追加していないため、実機接続ではHTTPSを使ってください。

- `GET /api/v1/disasters/active`（認証不要）で災害の開始・終了を判定
- `GET /api/v1/shelters/nearby?latitude=35.0&longitude=139.0&limit=20`（認証不要）で最大20件取得
- 避難所レスポンスは`items`を持つオブジェクト
- レスポンス例（テスト用の架空データ）:

```json
{
  "items": [{
    "id": "sample-shelter",
    "name": "サンプル避難所",
    "latitude": 35.6812,
    "longitude": 139.7671,
    "distanceMeters": 251,
    "capacity": 100,
    "currentOccupancy": 40,
    "isOverCapacity": false
  }]
}
```

距離はAPIの`distanceMeters`を使って昇順に並べ替えます。満員も一覧から除外しません。
`isOverCapacity: true`または滞在人数が収容人数以上なら「満員」と表示します。

### 端末別の準備

- Android: 通信・おおよその位置・正確な位置の権限をManifestに追加済み。
- iOS: 使用中の位置情報の説明文をInfo.plistに追加済み。Swift Package Managerで
  ビルドする場合は`BYPASS_PERMISSION_LOCATION_ALWAYS=1 flutter build ios`で
  常時位置情報の要求を無効にしてください。`path_provider_foundation`はiOSでのFFIロード障害を避けるため
  `pubspec.yaml`の依存関係オーバーライドで2.5.1に固定しています。上流修正を確認してから解除してください。
  実機ビルドは未確認です。
- Windows: プラグイン用のシンボリックリンク生成にはWindowsの開発者モードが必要です。
  Chrome実行とテストは、依存関係の取得後に`--no-pub`で検証できます。

### テスト

```sh
flutter test --no-pub
```

災害の有無・開始/終了・重複検知・アプリの背景移行に加え、
位置情報やAPIレスポンスを差し替え、権限拒否・距離順・満員表示・通信失敗・再取得を検証します。
実際のGPSとAPIの疎通確認は、端末およびAPIの準備後に別途行ってください。

A new Flutter project.

## 避難所マップ

アンケート送信後、OpenStreetMapまたは国土地理院地図を表示し、
`GET /api/v1/shelters` で取得した避難所をピン表示します。ピンを選択すると
`GET /api/v1/shelters/{shelterId}` から詳細を取得してカードに表示します。

避難所マップも共通の`API_BASE_URL`を使います。接続先の指定方法は「API接続」を参照してください。

地図タイルの利用時は各提供元の利用規約を確認してください。

## 利用者登録

初回起動時にUUID v4を生成して端末へ保存し、名前と任意の本人属性（性別・生年月・必要な配慮）を
`PUT /api/v1/users/{userId}` へ送信します。登録に成功すると初回アンケートへ遷移します。
UUIDは`shared_preferences`に、バックエンドから返される端末トークンは
セキュアストレージに保存します。

端末トークンを保存していれば、次の起動からは利用者登録を飛ばして、登録した直後と
同じ画面（災害の監視つきのアンケート）を表示します。
登録済み利用者はアンケート画面右上の世帯メンバー画面から本人を選び、属性を確認・更新できます。
世帯情報は`GET /api/v1/me/household`で取得し、更新は
`PATCH /api/v1/me/household/members/{userId}`で行います。メンバーは
`POST /api/v1/me/household/members`で追加し、
`DELETE /api/v1/me/household/members/{userId}`で削除します。端末未登録の家族メンバーのみ削除でき、
避難所に滞在中の場合はチェックアウト後に削除してください。
チェックイン時は、未滞在の世帯メンバー全員が初期選択されます。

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

避難所データには少なくとも`id`（または`shelterId`）、`name`（または
`shelterName`）、`latitude`、`longitude`が必要です。混雑状況は`crowding`、
`congestion`、`status`のいずれか、距離は`distanceMeters`または`distance`を
利用できます。

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
