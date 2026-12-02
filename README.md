<p align="center">
  <img src="icons/bento.png" width="160" alt="Bento app icon">
</p>

<h1 align="center">Bento</h1>

<p align="center">A native macOS chat front-end for Claude Code.</p>

Bento is a small native macOS app (Swift / SwiftUI) that runs the
[Claude Code](https://docs.anthropic.com/en/docs/claude-code) CLI in
`stream-json` mode and shows each session as a messaging-style conversation
instead of a raw terminal. Every conversation gets its own pixel-art sushi
avatar, and a real terminal (SwiftTerm) is still one shortcut away.

> **Unofficial.** Bento is an independent hobby project. It is not affiliated
> with, endorsed by, or supported by Anthropic. "Claude" and "Claude Code" are
> trademarks of Anthropic.

## Highlights

- **Chat-style conversations**: message bubbles split by paragraph, grouped
  bubbles, inline timestamps, day separators, replies/quotes, reactions,
  read/queued states, quick replies and "read more" for long answers.
- **Several conversations at once**: a sidebar with search and filters
  (all / waiting / working), plus a mosaic view to watch many agents side by side.
- **Steps panel**: tool calls appear as compact steps you can expand; file edits
  and links become cards.
- **"Why?" and learning trail**: optionally ask a fast model to explain any step
  in plain language, and get a short summary when a conversation is done
  (collected in the Trail tab).
- **Automatic titles**: conversations are named in the background with a quick
  Haiku call.
- **Pixel sushi avatars and themes**: several light and dark themes, pixel fonts,
  an animated onigiri mascot while the agent is working.
- **Notifications**: Notification Center banners, Dock badge and optional
  8-bit / soft sound effects when a conversation finishes or needs you.
- **Real terminal tabs** when you need them (SwiftTerm).

The UI text is currently in Brazilian Portuguese.

## Requirements

- macOS 26 or later (Apple Silicon tested)
- Xcode 26 / matching Swift toolchain (macOS 26 SDK)
- [Claude Code](https://docs.anthropic.com/en/docs/claude-code) installed and
  logged in (`claude` must work in your shell; Bento looks it up through your
  login shell and falls back to `~/.local/bin/claude`)

## Build and run

```sh
git clone <this repo> bento
cd bento
./build.sh
```

`build.sh` compiles the Swift package in `app/`, assembles `build/Bento.app`
(icon, bundled fonts and sounds) and installs it to `/Applications/Bento.app`.
If Bento is already running, the install is deferred until you quit it, so open
sessions are never killed.

To only compile (no app bundle, no install):

```sh
cd app && swift build -c release
```

### Code signing

`build.sh` signs the app with a local self-signed code-signing certificate if
one is found in your keychain (name taken from `BENTO_SIGN_ID`, default
`Kevyn Dev`). A stable certificate keeps macOS permissions such as Full Disk
Access from being reset on every rebuild. If no such certificate exists, the
app is signed ad-hoc, which works fine for local use.

```sh
BENTO_SIGN_ID="My Local Dev Cert" ./build.sh
```

## Optional local files

- `~/Library/Application Support/Bento/equipe.txt`: a comma-separated list of
  people names given to the title generator as extra context. Missing file =
  no extra context.
- Conversation titles also use the project names from Claude Code's memory
  index (`~/.claude/projects/<home>/memory/MEMORY.md`) if it exists.

## Repository layout

```
app/        Swift package (executable target "Dashi", the app's original codename)
build.sh    builds and installs Bento.app
fonts/      bundled pixel fonts (SIL Open Font License, see fonts/LICENSE-*.txt)
icons/      app icon
sounds/     generated sound effects (see tools/sons*.py)
tools/      small scripts used to generate the icon and sounds
```

## Credits

- [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) by Miguel de Icaza (MIT)
- [Departure Mono](https://departuremono.com) by Helena Zhang (OFL 1.1)
- [Monocraft](https://github.com/IdreesInc/Monocraft) by Idrees Hassan (OFL 1.1)

## License

MIT, see [LICENSE](LICENSE). Bundled fonts keep their own SIL Open Font License.
