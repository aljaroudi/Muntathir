# Muntathir · منتظِر

Prayer times, Hijri calendar, daily Quran verses, and Qibla, localized into 15 languages.

## Repository

- [`apple/`](apple/README.md): iPhone/iPad app, Apple Watch, widgets, and tests.
- [`android/`](android/docs/README.md): Kotlin + Jetpack Compose port (in progress).
- [`web/`](web/README.md): Astro landing page.
- [`backend/`](backend/README.md): semantic search service.
- [`telegram/`](telegram/README.md): Telegram bot and Mini App.
- [`shared/fixtures/`](shared/fixtures/): test fixtures for both platforms.
- [`shared/figures/`](shared/figures/): religious-figure dataset.

## Shared calculations

[The Rust core](shared/rust/README.md) supplies calendar, prayer, text and other domain rules. Follow its toolchain setup before building native apps. Run `just core-package` to verify all bindings and regenerate the mobile packages. The web, Telegram and search API use the checked-in WebAssembly package. Run `just core-search` before standalone Python ingestion.

## Commands

Install [just](https://github.com/casey/just) (`brew install just`) and run `just` from the repository root to list recipes. Common ones:

```sh
just apple-build
just apple-test
just web-dev
just backend-start
just data-build --dry-run
just version 1.2.0
just lane ios beta    # Fastlane lanes take key:value args
```

For release setup, see [fastlane/SETUP.md](fastlane/SETUP.md).

## Annotating poems

Run `just literature-editor` on your Mac. It edits the poems in `shared/literature/` directly: those files ship in the iOS, macOS and Android apps. **⌘P** opens one, and **⌘S** saves it back to its file after checking it. Commit the change to ship it. A new poem asks for a file name, such as `madaris-ayat`, the first time you save it.

The editor is a Bun app in `tools/literature-editor/`: the server is `src/server.ts`, the page is under `src/client/`, and `src/poem.ts` holds the file format both share. Run `bun run check` there to typecheck, check formatting and test.

The editor is keyboard-first. Type or paste the poem, select a phrase, and press **⌘Enter**. A note opens under the phrase. Write the note and press **⌘Enter** to save, or **Esc** to close it. Unsaved text stays as a dashed draft. With no selection, **⌘Enter** edits the note under the caret, or notes the word under it.

| Key                                   | Action                                                                 |
| ------------------------------------- | ---------------------------------------------------------------------- |
| **⌥1** / **⌥2** / **⌥3**              | Switch the open note between general, word meaning and person          |
| **⌘G**                                | Suggest a word meaning again                                           |
| **⌘]** / **⌘[** (or **F8** / **⇧F8**) | Next or previous note                                                  |
| **⌘⇧Enter**                           | Move a note to another phrase                                          |
| **⌘⇧⌫**                               | Remove a note (**⌘Z** brings it back)                                  |
| **⌃1**…**⌃9**                         | Switch edition                                                         |
| **⌘⇧L**                               | Set the speaker (لسان الحال) of the lines under the caret or selection |
| **⌘.**                                | Description, authors, reciters, language and credits                   |
| **⌘P**                                | Open a poem from `shared/literature/`                                  |
| **⌘S** / **⌘⇧S**                      | Save to its file / download a draft                                    |
| **⌘K**                                | Search all commands                                                    |
| **⌘/**                                | List every shortcut                                                    |

The right rail lists every note in reading order and follows the caret. The status bar shows the keys that apply right now. On Windows and Linux, use Ctrl for ⌘, and Alt+digit to switch editions.

A word-meaning note with no text yet fills itself with a suggested gloss from Gemini (`gemini-flash-latest`, through the AI SDK). The request includes the poem's title and poet, the lines around the phrase, and the poem's other meaning notes as examples of the style. Review the suggestion and edit it before **⌘Enter**. **⌘G** asks for a new one. The editor server reads `GEMINI_API_KEY` from the environment, or from `backend/.env` if it isn't set.

For a person note, pick a verified Figure from the suggestions with ↑/↓ and Enter, or type a new person's name. Pick the same person again for later mentions. **Add translation** (in ⌘K) gives each language its own text, credits, and notes.

Work in progress is also kept in the browser, so a reload never loses it. If a file changed on disk and you have no unsaved edits, the editor reloads it. **Download draft** (⌘⇧S) saves a backup you can reopen with ⌘O, including unfinished notes. The bilingual fixture in `shared/fixtures/bilingual-poem.json` opens the same way. Where each poem's text comes from is recorded in `shared/literature-sources.md`.

The description is a short account of the poem's significance or backstory, such as the occasion it was composed for. It belongs to each edition, so a translation carries its own, and the apps show it under the poet's name. Keep notes for things tied to a particular phrase.

When lines are spoken in someone's voice (لسان الحال), put the caret on them, or select several, and press ⌘⇧L to pick the speaker. "Someone else…" takes any name, and "The poet's own voice" clears it. A speaker part always covers whole lines and can't cut through a note's phrase. The apps show «بلسان حال …» above the part.

Reciters are the people who recite a poem. Write one per line in the details panel, optionally followed by a link to the recording (`باسم الكربلائي https://…`). The apps list them under the poem and open the link.

## Git hooks

```sh
brew install swiftformat
git config core.hooksPath .githooks
cd web && bun install --frozen-lockfile
```

- **Pre-commit** runs SwiftFormat on `apple/` and blocks the commit if anything changed (it never stages for you). It also runs web format and lint checks.
- **Pre-push** runs `just apple-test`, then web type checks, the production build, and build-output tests. Set `TEST_DESTINATION` to choose the simulator.
