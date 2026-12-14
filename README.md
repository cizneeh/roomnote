# Roomnote

macOS 用の家具配置アプリ。平面図と俯瞰の3D、室内視点を切り替えて複数の配置を比較できます。アプリと CLI は同じ Swift のモデルと JSON を使います。サーバーや外部サービスの設定は不要です。

## ビルドと起動

macOS 15 以上、Swift 6 と macOS SDK を含む Xcode を使用します。外部パッケージはありません。

```sh
./build.sh
open Roomnote.app
```

初回は架空のワンルームが開きます。次回以降は Finder から `Roomnote.app` を開けます。アプリはローカルビルド用のアドホック署名です。ソースを Xcode で開くときは `Package.swift` を選びます。

## 操作

| 場所 | 操作 |
| --- | --- |
| 家具 | クリックで空き場所に追加、平面図までドラッグして位置を指定 |
| 平面図 | ドラッグで移動、四隅でサイズ変更、右の欄で数値入力 |
| 矢印キー | 1 cm 移動。Shift 併用で 10 cm |
| Option + ドラッグ | 1 cm 刻み |
| R ／ Shift + R | 右 ／ 左に 90° 回転 |
| ⌘D ／ Delete | 複製 ／ 削除 |
| ⌘Z ／ ⇧⌘Z | 取り消し ／ やり直し |
| 定規 | ドラッグした2点間の距離 |
| 案のメニュー | 切り替え、名前変更、複製、比較、初期配置、削除 |
| 3D | ドラッグで俯瞰角度、スクロールで拡大縮小 |
| 視点 | 小さい平面図でカメラを移動、扇の先で向きを指定。映像のドラッグで見回し、矢印キーで移動 |
| 書き出し | 平面図の SVG、視点の JPEG、全案の JSON |

寸法の単位は cm です。周囲の空きと衝突は家具の外接長方形で計算します。扉の可動域などは注意として扱います。引き出しや椅子を引く距離、施工上の誤差は別途ご確認ください。3D は簡略モデルです。

## 構図と写真

「視点」の＋でカメラ設定を案ごとに登録できます。「構図保存」は、その時点の家具配置とカメラ、間取り、1536 × 1024 の3D画像をまとめて記録します。以降の編集は保存済みの構図に影響しません。

写真風の仕上げは、このフォルダを読める画像生成対応のアシスタントに依頼します。保存画面で依頼文をコピーできます。アプリから画像や間取りが自動で送信されることはありません。

## CLI

```sh
./roomnote layout list
./roomnote layout duplicate "ワンルーム" "別案"
./roomnote furniture list
./roomnote furniture move "電子ピアノ" --dx 20
./roomnote furniture rotate "音楽机" --degrees 90
./roomnote furniture resize "音楽机" --w 140 --d 70
./roomnote camera set --angle 300 --eye 145 --fov 82
./roomnote inspect
./roomnote path
./roomnote latest
./roomnote --help
```

家具名が重なる場合は ID を使います。座標は右が +X、下が +Y。家具は中心基準、壁・床は左上基準です。回転は時計回りです。カメラの向きは図の上が 0°、傾きは上向きが正、画角は水平です。

アシスタントは `./roomnote state` で現在の revision と案を確認し、`./roomnote --revision N --plan ID furniture move ...` のように変更します。指定した案は保存時にアクティブになります。保存後に `./roomnote inspect` で重なりと余白を確認できます。起動中のアプリは外部の保存を自動で反映します。編集中に競合した場合は編集中の案を別案として保存できます。

写真を作る場合は `./roomnote latest` の id または依頼で指定された id に対応する `views/<id>.jpg` を構図の参照画像に、`views/<id>.json` を配置と寸法の資料にします。

## 保存先

アプリと CLI は共通で `~/Library/Application Support/Roomnote/` を使用します。`./roomnote path` で保存先を確認できます。アプリ本体の置き場所には依存しません。

- `room.json` に全案を自動保存します。初期配置は `initial.json`、変更前のデータは `backup/` に最大50回分残ります。
- `views/` に構図ごとの JPEG と JSON が入ります。最新の参照は `latest.json` です。
- 保存フォルダは「レイアウト」メニューから開けます。旧版から移行するときは、旧版のサーバーを終了して、初回起動前に `data/` の中身を上の保存先へコピーしてください。`room.json`、`initial.json`、`views/` は従来の形式のまま利用できます。
- `ROOMNOTE_DATA` でアプリと CLI の保存先を明示できます。実際の間取り、写真、バックアップは Git の管理対象外にしてください。

## 開発

SwiftUI、AppKit、Core Graphics、RealityKit、Metal を使用しています。

```sh
swift test
swift build
ROOMNOTE_DATA="$PWD/tmp/native/data" ROOMNOTE_TEST_RENDER=1 .build/debug/RoomnoteDesktop
```

最後のコマンドはデバッグビルド用の描画・編集テストです。テスト専用の `tmp/native/data` を使い、アプリ画面と3D画像を `tmp/screenshots/` に書き出します。
