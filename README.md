# コミケ買い物リスト（本番版）

登録なし・URLをLINEに貼るだけで、メンバー全員が同じ買い物リストと地図を見られるアプリです。
データは割り勘アプリと同じ Supabase プロジェクトに保存します（表の名前は `comiket_` で始まるので、割り勘アプリの表とはぶつかりません）。

## ファイル

| ファイル | 役割 |
| --- | --- |
| `index.html` | アプリ本体 |
| `sw.js` | 圏外でもアプリを開けるようにする仕組み |
| `manifest.webmanifest`、`icon-192.png`、`icon-512.png` | ホーム画面に追加したときの名前とアイコン |
| `supabase/schema.sql` | Supabase に1回だけ実行する命令文 |

## 公開の手順（最初の1回だけ）

### 1. Supabase に表を作る
1. Supabase の画面で、左メニューの「SQLエディタ」を開く
2. 新しいクエリを開いて、`supabase/schema.sql` の中身を全部貼り付ける
3. 「Run」を押す。「Success」と出れば完了（何回実行しても壊れません）

### 2. GitHub に置く
1. GitHub で新しいリポジトリを作る（名前の例：`comiket-shoplist`。Private で大丈夫です）
2. 「uploading an existing file」から、このフォルダの中身を全部ドラッグして「Commit changes」

### 3. Vercel で公開する
1. Vercel で「Add New…」→「Project」→ 2 のリポジトリを「Import」
2. Framework Preset は「Other」のまま、何も変えずに「Deploy」
3. 発行された URL（例：`https://comiket-shoplist.vercel.app`）を開けば使えます

### 4. 止まらないようにする（自動の見回り）
Supabase の無料プランは1週間使われないと止まるので、GitHub が3日ごとに軽く問い合わせる仕組みを入れてあります（`.github/workflows/keepalive.yml`）。
- 「.」で始まるフォルダはパソコンで見えないことがあり、ドラッグで上がらない場合があります。そのときは GitHub で「Add file」→「Create new file」を押し、ファイル名に `.github/workflows/keepalive.yml` と入力して、中身を貼り付けて保存してください
- 保存したら GitHub の「Actions」タブ →「Supabase keep-alive」→「Run workflow」で1回動かし、緑のチェックが付けば成功です
- Public でも Private でも動きます。Public の場合、GitHub は60日間更新のないリポジトリの自動実行を止めるので、40日以上更新がないときだけ見回りが `.github/keepalive-stamp.txt` を更新して止まらないようにしています

## 使い方
1. 幹事が URL を開き、「新しく作る」でイベント名とメンバーを入れる → 共有用 URL が出る
2. その URL を LINE グループに貼る
3. メンバーは URL を開いて自分の名前を選ぶ
4. iPhone は Safari の「共有」→「ホーム画面に追加」、Android は Chrome のメニュー →「ホーム画面に追加」をしておくと、圏外でも開けて、データも消えにくくなります
5. 前日までに家の Wi-Fi で一度開いておくと、地図や画像がスマホに保存されて当日の通信が少なくなります

## 更新するとき
- GitHub で `index.html` などを差し替えると、Vercel が自動で公開し直します
- `sw.js` の `CACHE = 'comiket-shoplist-v1'` の番号を上げると、みんなのスマホに新しい版が確実に届きます

## 注意
- URL を知っている人はだれでも見られます。身内だけで共有してください
- 公式の配置図の画像は身内での利用にとどめてください
- 画像の保存先（Supabase Storage）の無料枠は 1GB で、割り勘アプリと共有です。画像は自動で小さくしてから保存します
- 自動の見回りが止まっていて Supabase が一時停止したときは、Supabase の画面から再開できます
