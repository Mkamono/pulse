# Pulse

Apple Silicon Mac 用のシステムモニタ。macOS 14 以降で動作します。SwiftUI と macOS の API を使い、外部ライブラリ、管理者権限、ログイン時の常駐は不要です。

<img src="docs/preview.png" width="920" alt="CPU、メモリ、ネットワーク、ディスクI/O、GPU、ストレージを一覧できる概要画面">

*グラフやプロセスの表示にはサンプルデータを使用しています。*

## インストール

[Releases](https://github.com/Mkamono/pulse/releases) の arm64 ZIP を展開して Pulse.app を /Applications に移動するか、[mise.example.toml](mise.example.toml) のブロックを mise の設定に追加し、次を実行します。

```sh
mise bootstrap packages apply macos-app:pulse
```

ローカルビルドと配布版は ad-hoc 署名で、公証はしていません。手元でビルドする場合は Xcode Command Line Tools が必要です。

```sh
bash scripts/test.sh
./scripts/build-app.sh
open dist/Pulse.app
```

## 使い方

- CPU 詳細では「コア別」で各コアの使用率を色分けして重ねます。コア名にカーソルを置いて強調し、クリックで固定・解除します。「合計」は全コアの平均です。

- 右上の拡大ボタンか ⌘0 でデスクトップいっぱいに広げ、もう一度で元に戻せます。ウィンドウの端は自由にドラッグできます。幅が狭い場合は1列表示に切り替わります。

- カードを押すと詳細を開きます。⌘[ で概要に戻ります。CPU とメモリはプロセス名・PID で検索でき、概要を経由して両画面を切り替えても検索条件を維持します。別の指標の詳細を開くと検索条件を解除します。サイドバーを隠した場合は「…」から省電力を変更できます。
- 1分・5分・15分で表示範囲を切り替え、グラフにポインタを重ねると時刻と値を確認できます。平均と最大は表示期間内のサンプルを使います。
- ⌘P で一時停止・再開、⌃⌘S でサイドバーの開閉。概要の「プロセス」をオフにすると、概要画面ではプロセスの収集も止まります。
- 2秒ごとに計測し、プロセスは約6秒、容量は約30秒ごとに更新します。サイドバーの省電力をオンにすると更新間隔が5秒、プロセスは約10秒になります。ウィンドウが完全に隠れると計測を停止します。再開直後は差分の確定まで「—」を表示します。
- 履歴はメモリ内に最大15分間保持します。計測結果のファイル保存・外部送信はありません。

## 数値の読み方

- CPU 全体は全コアの平均、個別プロセスは1コアを100%とします。プロセスは取得権限があるものに限ります。
- メモリはアプリの推定使用量、確保済み、圧縮の合計です。メモリ表示は1024進です。プロセスの RSS は共有領域を含むため合計は一致しません。
- ネットワークは有効な en 系の合計、ディスク I/O は IOBlockStorageDriver の合計です。速度とストレージは1000進です。容量は起動ディスクのデータボリュームを参照します。
- GPU は AGXAccelerator が公開する値、熱状態は macOS の thermalState です。ドライバが統計を提供しない場合、使用率は「—」になります。

## リリース

Apple Silicon の Mac で GitHub CLI にログインし、main に変更を push して CI を確認します。公開には `mise.example.toml` より新しいバージョンを指定します。

```sh
scripts/release.sh --dry-run
scripts/release.sh --publish X.Y.Z  # 実際のバージョンに置き換える
```

コミット済みの HEAD を一時ディレクトリでテスト、ビルドし、ZIP を展開して署名、arm64、バージョンを検証します。未追跡ファイルは含みません。公開時はリモートの main と一致し、追跡ファイルに変更がない状態で実行します。スクリプトがタグと GitHub Release を作成し、再取得した ZIP の SHA-256 を照合して `mise.example.toml` を main に反映します。

Mac が使えない場合は、最新の main から次の手順で GitHub ホストのランナーを使います。タグの push だけでは公開されません。

```sh
tag=vX.Y.Z
git push origin "HEAD:refs/tags/$tag"
gh workflow run release.yml --ref "$tag"
```

同じ版を両方から公開しないでください。失敗した場合はタグ、Release、配布ファイル、`mise.example.toml` の順に確認し、完了した処理を繰り返さずに残りを復旧します。
