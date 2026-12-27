[![ライセンス: MIT](https://img.shields.io/badge/%E3%83%A9%E3%82%A4%E3%82%BB%E3%83%B3%E3%82%B9-MIT-2e7d32)](LICENSE)

<img src="docs/icon.png" width="128" alt="MacRenamer のアイコン">

# MacRenamer

日本語 | [English](#english)

ファイルやフォルダーの名前を、その場でまとめて変更する Mac 用アプリです。
コピーや別フォルダーへの保存はせず、指定したファイルの名前だけを変えます。

- **対応環境:** Apple Silicon の Mac、macOS 13 以降(動作確認は macOS 27)
- **表示言語:** 日本語、英語(macOS の言語に合わせて切り替わります)

![MacRenamer の画面。左に名前や連番の設定、右に写真 8 枚の現在の名前と変更後の名前が撮影日時順に並ぶ](docs/screenshot.png)

## インストール

1. このリポジトリーの Releases から DMG をダウンロードして開きます。
2. `MacRenamer.app` を `Applications`(アプリケーション)フォルダーへドラッグします。

   <img src="docs/install-1-dmg.png" width="380" alt="DMG を開いた画面。MacRenamer.app から Applications フォルダーへの矢印">

3. 「アプリケーション」フォルダーの MacRenamer を開きます。初回は警告が出るので、次の手順で許可します。

### 初回に「開いていません」と出たら

MacRenamer は Apple の公証を受けていないため、初回は macOS に止められます。
ダウンロード元がこのリポジトリーの Releases であることを確かめてから進めてください。画像は macOS 27.3 のものです。

**①** 警告が出たら「**完了**」を押します。「ゴミ箱に入れる」を押すと、アプリが削除されるので注意してください。

<img src="docs/install-2-warning.png" width="296" alt="「MacRenamer.app は開いていません」という警告。「完了」に 1 の印">

**②**「システム設定 > プライバシーとセキュリティ」を一番下までスクロールし、「"MacRenamer.app" がブロックされました」の横にある「**このまま開く**」を押します。

<img src="docs/install-3-open-anyway.png" width="482" alt="「プライバシーとセキュリティ」のセキュリティ欄。「このまま開く」に 2 の印">

この表示は、①で「完了」を押したあとに出ます。見当たらないときは、もう一度 MacRenamer を開いて①からやり直してください。

**③** もう一度確認画面が出たら、開くほうを選びます。パスワードや Touch ID を求められたら、画面の案内に従ってください。

この操作は初回だけですが、更新版を入れたときは再び必要になることがあります。

### フォルダーへのアクセスを確認されたら

デスクトップ、書類、ダウンロード、外付けドライブなどのファイルを初めて追加すると、macOS がアクセスしてよいかを確認することがあります。
名前を変更するには許可してください。

## 使い方

1. ファイルやフォルダーをウインドウにドロップします(「追加…」からも選べます)。
2. 並び順を選びます。名前・撮影日時・更新日時・作成日時・サイズ・拡張子のほか、行のドラッグで自由に並べ替えられます。
3. 左側で変更内容を決めます。変更後の名前は一覧にすぐ表示されます。
4. 「○ 個の名前を変更」を押します。

フォルダーを追加したときは「中のファイル」「サブフォルダーの中も」「フォルダー自体の名前」から対象を選べます。

## 変更できる内容

- 元の名前を残す(文字の置換も可能)/新しい名前にする
- 先頭・末尾への文字の追加
- 連番(位置・開始番号・桁数・区切り文字、フォルダーごとの振り直し)

拡張子は変わりません。

撮影日時は写真に記録された日時(Exif)です。記録がないファイルや動画、クラウドから未ダウンロードの写真は、名前順で最後に並びます。

## 間違いを防ぐしくみ

- 名前の重複や使えない文字があると、理由を赤字で表示し、実行できません。
- 既存のファイルは上書きしません。途中で失敗したら、変更済みの分も元の名前に戻します。
- 「元に戻す」で変更前の名前に戻せます(アプリを終了するまで)。

## ビルド

```bash
scripts/build.sh
```

`dist/` に `MacRenamer.app` と DMG ができます。テストは `swift test` で実行します。

## ライセンス

[MIT License](LICENSE)

---

## English

MacRenamer is a Mac app that renames files and folders in bulk, right where they are.
It makes no copies and asks for no output folder. Only the names of the files you choose are changed.

- **Requirements:** Apple Silicon Mac, macOS 13 or later (tested on macOS 27)
- **App language:** English and Japanese (follows the macOS language)

![MacRenamer window with naming and numbering options on the left, and the current and new names of eight photos sorted by capture date on the right](docs/en-screenshot.png)

### Installation

1. Open this repository's [Releases](https://github.com/Yoshi-cad/MacRenamer/releases/latest), then download and open the DMG listed under Assets.
2. Drag `MacRenamer.app` to the Applications folder.

   <img src="docs/install-1-dmg.png" width="380" alt="Drag MacRenamer.app to the Applications folder">

3. Open MacRenamer from the Applications folder. A warning appears the first time; follow the steps below.

#### If macOS says the app was not opened

The app is not notarized by Apple, so macOS blocks it the first time. Make sure you downloaded it from this repository's Releases, then follow these steps. The images show macOS 27.3.

1. In the warning, click "Done" (「完了」 in the image, which shows the warning in Japanese). Do not click "Move to Trash" (「ゴミ箱に入れる」), which deletes the app.

   <img src="docs/install-2-warning.png" width="296" alt="Step 1: click Done in the warning">

2. Go to System Settings > Privacy & Security, scroll to the bottom and click "Open Anyway" next to the message about MacRenamer.app. If it is not there, open MacRenamer again and repeat step 1.

   <img src="docs/en-install-3-open-anyway.png" width="504" alt="Step 2: click Open Anyway in Privacy & Security">

3. If macOS asks again, choose to open the app and follow the instructions for your password or Touch ID.

You may need to repeat this after installing an update.

macOS may also ask for access when you first add files from the Desktop, Documents, Downloads or an external drive. Allow it so that the files can be renamed.

### How to use

1. Drop files or folders onto the window, or click "Add…".
2. Choose the order with "Sort by": name, capture date, modified date, created date, size or extension. You can also drag rows into any order.
3. Set the changes on the left. The new names appear in the list right away.
4. Click "Rename ○ Items".

When you add a folder, choose what to rename under "Rename":

| Option in the app | What is renamed |
|---|---|
| Files inside | Files in the folder |
| Including subfolders | Files in the folder and its subfolders |
| Folder names | The folder itself |

### What you can change

- Keep the original name (with optional find and replace), or give a new name
- Add text to the beginning or end
- Add numbers, with a choice of position, starting number, digits and separator, and optional restart for each folder

File extensions are not changed.

The capture date is the one recorded in the photo (Exif). Files without one, videos, and cloud photos that are not downloaded are listed last, in name order.

### Protection against mistakes

- If names clash or contain characters that cannot be used, the reason is shown in red and renaming is disabled.
- Existing files are never overwritten. If renaming fails partway, files already renamed get their original names back.
- "Undo" restores the previous names until you quit the app.

### Building

```bash
scripts/build.sh   # creates the app and DMG in dist/
swift test         # runs the tests
```

### License

Released under the [MIT License](LICENSE).
