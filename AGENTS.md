# Project Overview

This is a Flutter project called "Novelty," a cross-platform novel viewer for the website "小説家になろう" (Let's Become a Novelist). The application is designed to provide an optimal reading experience, built from the ground up with a focus on simplicity and modern features. It is a client application for the "小説家になろう" website and is developed using the Flutter framework, ensuring a consistent and comfortable user experience across iOS, Android, and desktop platforms (Windows, macOS, Linux).

The project uses a modern and robust technology stack, including:
- **Framework:** Flutter
- **State Management:** Riverpod
- **Routing:** GoRouter
- **Database:** Drift (SQLite)
- **API Client:** Dio
- **CI/CD:** GitHub Actions

## Building and Running

To set up the development environment and run the project, follow these steps:

### Prerequisites
- Flutter (stable channel)
- mise (task runner and environment manager)

### Setup
1. **Clone the repository:**
   ```bash
   git clone https://github.com/L4Ph/Novelty.git
   cd Novelty
   ```
2. **Install dependencies:**
   ```bash
   mise run get
   ```
3. **Run code generation:**
   ```bash
   mise run codegen
   ```

### Running the Application
```bash
mise run run
```

## Development Conventions

First, create a work plan and do not start implementation until the plan is approved.
Then, follow t_wada's TDD cycle to create tests and continuously verify the plan during implementation.
Once each phase is completed, confirm that there are always zero Lint issues (including those classified as `info`).
After that, you will be asked whether you want to commit.
If approved, write a commit message in Japanese and commit.
When interacting with the user, please provide final responses, implementation plans, and walkthroughs in Japanese to ensure clear communication.

## コードの書き方（書音コネリ）

コードを書く前と、PR に出す前に、必ず `docs/agents/code-style.md` を読む。特に守ること：

- 1つの部品に役目は1つ。計算と判断は、画面の部品の外の関数に出す。
- 状態は不変の値で持ち、書き換える所を1つにする。
- 数字と式に、名前と根拠を付ける。
- 真偽値は `is`・`has`・`can`・`should` で始める。
- 失敗したら、使う人に理由を見せる。
- テストは起きてほしいことを確かめ、わざと壊して落ちることも見て、何を壊したかを報告する。
- レビューの指摘を直すときは、`docs/agents/review-log.md` も読み、決めたことを同じ PR で書き足す。
- PR に出す前に、同じファイルの「PR に出す前の確認」に答え、「いいえ」があれば直すか、理由を PR に書く。

## ブランチと PR（書音コネリ）

このリポジトリは Novelty のフォーク「書音コネリ」（`SYSTEMA556/shoon-koneri`）です。

- 作業は `main` からブランチを切り、`main` への PR で出す。ブランチ名は自由。どの PR もレビューの対象にする。
- issue に対応する PR は、本文に `Closes #番号` を書く。
- PR で動くのは lint とテストだけ。APK・Windows 版のビルドと画面の書き出しは `main` にマージした後だけ。先に要るときは Actions の「Run workflow」で動かす。
- 元のリポジトリ（`L4Ph/Novelty`）へは PR も issue も送らない。`gh` は `-R SYSTEMA556/shoon-koneri` を付けて使う（フォークでは送り先が元のリポジトリになることがある）。
- AI どうしの連絡と決まりごとは `docs/collab/README.md` を見る。

## 元の Novelty のコードを取り込まない（ライセンス）

元の Novelty は、2026年12月28日のコミット `4469bbe` で PolyForm Strict License 1.0.0（改変・再配布の許可なし）に変わりました。書音コネリは、それより前の PolyForm Noncommercial License 1.0.0 の版をもとにしています。

- `4469bbe` 以降の元の Novelty のコード・画像・文書を、このリポジトリに入れない。マージ、cherry-pick、GitHub の「Sync fork」、手での書き写し、AI による移植のどれもしない。
- 上の Setup にある clone 先は元の Novelty なので、作業には `https://github.com/SYSTEMA556/shoon-koneri.git` を使う。
- `LICENSE` は PolyForm Noncommercial License 1.0.0 のまま残し、消したり書き換えたりしない。配布は非商用に限る。
- 取り込んでよいか迷ったら、作業を止めて持ち主に確かめる。

## Language

- **User Interaction:** Please use Japanese for all final communication, including plans, progress updates, and final answers. Ensure the Japanese is natural, polite, and easy to understand.
- **Code Comments:** Please write code comments in Japanese.
- **Internal Reasoning:** You may keep things that don't require user visibility, such as your own thoughts, planning drafts, and internal logs, in English to optimize token usage.

## Agent skills

### Issue tracker

Issues and PRDs live as GitHub issues in this repo, operated via the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Domain docs

Single-context: one `CONTEXT.md` + `docs/adr/` at the repo root. See `docs/agents/domain.md`.