# asqio SDK iOS

カスタマーサポート用サービス asqio の iOS/macOS 向けの SDK です。アプリ内でユーザーが問い合わせ（チケット）を作成し、運営者とメッセージをやり取りできる機能を提供します。

## 要件

- iOS 16.0+ / macOS 13.0+
- Swift 5.9+
- 外部依存なし（Apple の標準フレームワークのみ）

## インストール

### Swift Package Manager

`Package.swift` の `dependencies` に追加してください。

```swift
dependencies: [
    .package(url: "https://github.com/aspick/asqio-sdk-ios.git", from: "0.4.0")
]
```

または Xcode のメニューから **File > Add Package Dependencies...** を選択し、リポジトリ URL を入力してください。

## 使い方

### 1. SDK の初期化

アプリ起動時に `AsqioSupport.configure()` を呼び出して SDK を初期化します。

```swift
import AsqioSDK

AsqioSupport.configure(
    tenantKey: "your-tenant-key",
    jwtProvider: {
        // 現在の JWT トークンを返す
        return await authService.getToken()
    }
)
```

### 2. チケット一覧画面の表示

`ticketListView()` で SwiftUI の View を取得できます。

```swift
NavigationStack {
    AsqioSupport.shared.ticketListView()
}
```

コンテキスト情報を付与してチケットを作成することもできます。

```swift
AsqioSupport.shared.ticketListView(context: ["source": "settings"])
```

シートで表示するときは、`showsCloseButton` で左上に閉じるボタンを出せます。

```swift
.sheet(isPresented: $showsSupport) {
    AsqioSupport.shared.ticketListView(showsCloseButton: true)
}
```

通知やリンクから別の画面を開くときなど、アプリの側から画面を閉じることがあるなら、`onAsqioInputStateChange` で入力の状態を受け取れます。

```swift
AsqioSupport.shared.ticketListView(showsCloseButton: true)
    .onAsqioInputStateChange { inputState = $0 }
```

- `.empty`: 閉じても失われるものはありません。
- `.editing`: 書きかけの文か、選んだ画像があります。閉じると消えます。送信に失敗したあとも、この状態に戻ります。
- `.sending`: 送信しています。閉じると、送れたかどうかを利用者に知らせられません。

アプリの側から閉じたときは、次の状態が届くのを待たずに、`.empty` として扱ってください。

#### 画像の添付

`allowsImageAttachments` を `true` にすると、新規作成の画面と返信欄に、画像を付けるボタンが出ます（既定は `false`）。

```swift
AsqioSupport.shared.ticketListView(allowsImageAttachments: true)
```

- asqio の管理画面で、テナントの画像の添付も有効にしてください。無効のまま画像を送るとエラーになります。
- 1 通に 4 枚まで付けられます。長い辺が 3,000 px を超える画像は縮め、JPEG に変換して送ります。位置情報などの撮影情報と、元のファイル名は送りません。
- 写真を選ぶ画面は OS のものを使うので、写真へのアクセスの許可（`Info.plist` の記述）は要りません。
- 運営者が返信に付けた画像は、この設定に関係なく表示します。

### 3. プッシュ通知の登録

APNs デバイストークンを登録して、プッシュ通知を受け取れるようにします。

```swift
func application(
    _ application: UIApplication,
    didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
) {
    Task {
        try await AsqioSupport.shared.registerForPushNotifications(token: deviceToken)
    }
}
```

### 4. 未読数の取得

未読チケット数を取得してバッジ表示などに利用できます。

```swift
let count = try await AsqioSupport.shared.getUnreadCount()
```

## ライセンス

[MIT](LICENSE)
