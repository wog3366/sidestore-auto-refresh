# SideStore の自動更新を直した版

`ブラウザーの自動翻訳は切って読んでください。日本語の文まで訳されて、意味が変わります。`

ショートカットの「Refresh All Apps」が失敗する不具合を直し、うまくいった時の知らせをなくした、個人用の [SideStore](https://github.com/SideStore/SideStore) 0.7.0-alpha です。公式とは関係ありません。

> iPhone 1 台で、v1 の「Refresh All Apps」が成功しました（2026-12-23）。v2 は v1 から知らせの出し方だけを変えた版で、iPhone ではまだ試していません。Mac の上で調べた結果は「[確かめたこと](#確かめたこと)」にあります。

## 変わること

「Refresh All Apps」を実行した時の動きです。ほかは公式と同じです。

| 場面 | 公式 | この版 |
|---|---|---|
| SideStore を閉じている | 失敗することがある | 更新する |
| SideStore が裏に残っていて、時間がたった | 失敗する（閉じて開き直すまで） | 更新する |
| 更新がうまくいった | 「All apps have been refreshed.」と知らせる | 何も表示しない |
| Wi-Fi がない | エラーで止まる | 更新せず、その事を通知して終わる |

更新に失敗した時は、公式と同じように知らせます。ウィジェットから更新した時も、知らせるのは失敗した時だけです。

SideStore を開いておくことも、「Start EMProxy」を押しておくことも要りません。

## 入れ方

今の SideStore に上書きします。設定と、入れてあるアプリはそのまま残ります。

1. いつも手で更新する時と同じ状態にします（Wi-Fi につなぐ → WireGuard の「SideStore」をオン → SideStore を閉じて開き直す）。
2. Safari で [SideStore.ipa](https://github.com/wog3366/sidestore-auto-refresh/releases/latest/download/SideStore.ipa) をダウンロードします。
3. SideStore の「My Apps」で左上の「＋」を押し、ダウンロードした `SideStore.ipa` を選びます。
4. 「App Contains Extensions」と出たら「Keep App Extensions (Use Main Profile)」を選びます。App ID を増やさずに済みます。入らない時だけ、「Keep App Extensions (Register App ID for Each Extension)」でやり直します。
5. ホーム画面に戻ったら SideStore を開きます。「Settings」のいちばん下にある版の終わりに「+ fix 2」とあれば完了です。

前の版（「+ fix」）を入れてある時も、同じ手順で上書きします。

## 自動更新の設定

「ショートカット」に、この形のオートメーションを作ります。前に作った時刻の物は消します（iPhone を長くロックした後になり、失敗しやすいため）。

- **きっかけ**：「充電器」につないだ時。「すぐに実行」を選び、「実行時に通知」はオフにします（オンだと、動くたびに iOS が通知を出します）。
- **動作**：
  1. VPN の「SideStore」に接続
  2. 3 秒待機
  3. SideStore の「Refresh All Apps」
  4. VPN の「SideStore」から接続解除

SideStore を上にスワイプして閉じ、WireGuard もオフにしてから、一度手で実行します。うまくいった時は何も出ません。SideStore の「My Apps」で、アプリの残りの日数が「7 DAYS」になっていれば準備は終わりです。

SideStore の「Connection Config」にある「Device IP」は空のままで構いません（入れてあっても動きます）。

## 知っておくこと

- **毎回うまくいくとは限りません。** iPhone を長くロックした後は失敗することがあります（iOS の制限。[SideStore/SideStore#1723](https://github.com/SideStore/SideStore/issues/1723)）。期限は 7 日なので、そのうち 1 回うまくいけば足ります。
- **失敗が続いた時**は、期限の 24 時間前と 6 時間前に SideStore が通知します。SideStore の通知はオンのままにしてください。その時は手で更新します。
- **途中で失敗すると**、WireGuard がつながったまま残ります。通すのは SideStore の通信だけなので、ほかの通信には影響しません。
- **この版は自動では新しくなりません。** 「My Apps」で SideStore の「Update」を押すと公式の版に置き換わり、この直しは消えます。公式でも直ったら（[SideStore/SideStore#1839](https://github.com/SideStore/SideStore/issues/1839)）、そうしてください。
- **公式に戻すには**、[公式の SideStore.ipa](https://github.com/SideStore/SideStore/releases/tag/0.7.0-alpha) を同じ手順で入れます。もし SideStore が開かなくなったら、パソコンの iloader で公式の版を入れ直します。
- Apple の変更でサインインできなくなるなど、公式の SideStore と同じ理由で止まることはあります。

## 直した所

| 差分 | 内容 |
|---|---|
| [em_proxy.patch](patches/em_proxy.patch) | iOS は眠ったアプリの UDP の口を取り上げる。em_proxy がそれに気づいて作り直す（[SideStore/em_proxy#5](https://github.com/SideStore/em_proxy/pull/5) と同じ物。未マージ）。ほかに、開いたままの SideStore に VPN を 10 回つなぐと、その後はつながるまで毎回約 5 秒余計にかかっていたのを直す |
| [minimuxer.patch](patches/minimuxer.patch) | 起動した時や VPN がつながった時に iPhone の番地が見つからなくても、必要になった時に探し直す。更新の直前の確かめ（待つのは 0.25 秒）に返事が間に合わない時は、2 秒まで待ってもう一度確かめる |
| [SideStore.patch](patches/SideStore.patch) | 「Refresh All Apps」は、iPhone が返事をするまで最長 12 秒待つ。うまくいった時は何も表示しない。Wi-Fi がない時は、エラーにせずに通知を出す。版の表示に「+ fix 2」を付ける |

## 確かめたこと

**本物の iPhone**：1 台に v1 を入れ、「Refresh All Apps」が成功しました（2026-12-23）。v2 はまだ試していません。

ここから下は、v2 を組み立てた時に GitHub の Mac で調べた結果です（[手順](.github/workflows/build.yml)、[記録](https://github.com/wog3366/sidestore-auto-refresh/actions/runs/51244504116)）。

**iPhone に届くか**：SideStore をシミュレーターで動かし、本物の WireGuard（Mac 用）につないで、ショートカットと同じ「Refresh All Apps」を実行しました。同じ事を、SideStore の通信の部品だけでも試しています。両方を合わせた「届いた回数 / 試した回数」です。

| SideStore の状態 | Device IP | 公式 | この版 |
|---|---|---|---|
| 起動した直後 | 空 | 0 / 6 | 6 / 6 |
| 起動した直後 | 10.7.0.1 | 2 / 4 | 4 / 4 |
| 裏で眠った後 | 空 | 0 / 6 | 6 / 6 |
| 裏で眠った後 | 10.7.0.1 | 0 / 4 | 4 / 4 |
| 返事が 0.7 秒遅れた時（部品だけ） | 両方 | 0 / 6 | 6 / 6 |

- この版は、どれも 7 秒以内に届きました。
- VPN がつながる時の最初のやりとり（握手）だけを 50 回続けると、この版は 50 回とも一度で返事をしました（公式は 11 回目に返事をしませんでした）。

**何が知らされるか**：同じアプリで 4 つの場面を試し、ショートカットに返した答えと、SideStore が出した通知を記録しました。

| 場面 | 公式 | この版 |
|---|---|---|
| うまくいった | 答え「All apps have been refreshed.」 | なし |
| うまくいった（27 秒を過ぎた時とウィジェットの設定） | 答え「All apps have been refreshed.」と、通知「Refreshed Apps」 | なし |
| 失敗した（同じ設定） | エラーと、通知「Failed to Refresh Apps」 | 公式と同じ |
| Wi-Fi がない | エラー | 通知「There is no Wi-Fi, so no apps were refreshed.」 |

Mac では本当の更新はできないので、「うまくいった」は、更新が成功したことにして試しています。

**公式の IPA との違い**：ファイルの数、権限、つないでいるライブラリ、対応する iOS は公式と同じでした。違うのは、直した所と、組み立てた日時や Mac の版などの記録だけです。

**まだ確かめていないこと**：「ショートカット」アプリの画面での見え方（シミュレーターの「ショートカット」からは、SideStore を動かせませんでした）。更新がいつも時間内に終わるか。iOS はショートカットの動作を約 30 秒で打ち切り、間に合わない時は、続けるかを尋ねる表示が出ます。Mac の検査では iPhone の役がプログラムなので、届いた後の更新（Apple とのやりとりと、アプリの入れ直し）は試せません。

## ソースとライセンス

元の SideStore・minimuxer・em_proxy と同じ [AGPL-3.0](LICENSE) です。直しを当てたソース一式は、各[リリース](https://github.com/wog3366/sidestore-auto-refresh/releases)の `source.tar.gz` にあります。
