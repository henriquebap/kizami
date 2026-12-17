# Architecture

*[Leia em português](ARCHITECTURE.pt-BR.md)*

Kizami is one binary: launched without arguments it is the menu-bar app that draws the island; with arguments (`Kizami enviar …`, `Kizami claude`) it is the command line that talks to the running app and exits.

## The flow

```
sources ──► Mural ──► IlhaView (one per display, inside a Janela)
   │                     ▲
   └──── own state ──────┘   (now playing, sessions, today, interests, apps, Kanji)
```

- **Sources** produce activities or their own observable state:
  - activities sent by other apps and scripts (`Correio`);
  - Claude Code sessions (`Claude`);
  - calendar reminders (`Agenda`);
  - interests reminders and the live score (`Interesses`, `Placar`);
  - the rain alert (`Tempo`) and the timer's end (`Cronometro`);
  - GitHub CI and reviews (`GitHub`) and downloads in progress (`Downloads`);
  - battery and Dock badges (`Mac`);
  - the shortcut prompts (`Atalhos`, `KanjiAba`).
- **`Mural`** keeps the activities:
  - at most 8, sorted by priority and then arrival (`Mural.antes`);
  - expiry, and the stack of up to 3 notices that drop the island for a few seconds;
  - the click actions of Kizami's own sources, plus the one fixed click on Kanji's finished transcription (`deFora`: it opens, but never counts as an own source over full screen).
- **`IlhaView`** draws one island from all of it. **`Janela`** is one display's `NSPanel`: it polls the cursor to open and close the island, lets clicks through while closed, and hides on a full-screen display.
- **`Kizami`** (in `KizamiApp.swift`) is the composition root: it creates the sources once and one `Janela` per display, rebuilt when displays change.

## The protocol

Distributed notifications, named `io.github.henriquebap.kizami.<action>`, with the payload in `object` and `deliverImmediately: true`:

| Action | Object |
|---|---|
| `enviar` | Activity JSON: `id`, `titulo`, `detalhe?`, `simbolo?`, `cor?`, `expira?`, `prioridade?`, `progresso?` |
| `remover` | the id |
| `limpar` | nothing |
| `entrega` | `{app, texto, minutos?}` from `Kizami entrega`; `Entregas` keeps the order and moves its ring towards the expected time, once a minute and only while there is one |
| `claude` | `{id, pasta, evento, app}` from `Kizami claude` (Claude Code hooks, [CLAUDE-HOOKS.md](CLAUDE-HOOKS.md)) |

Any local process can post, so everything that arrives is data:
- validated by `Atividade.validar`: length caps, no invisible or direction characters, known colors and priorities, existing SF Symbols;
- shown with `Text(verbatim:)`;
- never opened or run. Click actions exist only for Kizami's own sources, with one exception: Kanji's finished transcription (id `kanji-transcricao`, no `progresso`) gets a fixed click that asks Kanji to open it. It reads nothing from the payload, so an imitation can only open Kanji, and it doesn't show over full screen.

The other way, Kizami posts two notifications to Kanji, `io.github.henriquebap.kanji.<action>`:

| Action | Object |
|---|---|
| `transcreverLink` | the copied link (http/https with a host); sent only when Kanji's Info.plist has `KanjiRecebeLink` |
| `abrirTranscricao` | nothing; open the latest transcription |

## The island's shapes

The person's choices (`Personalizacao`: tabs, Home sections, the order of the wings) are read where each decision already lives (`Cabecalho`, `painelAtual`, `asaAtual`), never as `if`s spread across views.

`Geometria` is pure. It is tested with real screen measurements and decides every size:

| State | Shape |
|---|---|
| resting | a pill slightly larger than the notch |
| closed (`compacta`) | wings around the notch: up to 3 icons, the timer's countdown or the live score (`asaAtual` picks one) |
| notice (`aviso`) | up to 3 lines below the notch |
| open (`aberta`) | the header (tabs and ⚙︎), then the sections that have something to show |

The hover area and the drawn shape always come from the same functions (`tamanhoFechado`, `tamanhoAberto`), so they can't drift apart.

## Full screen

macOS draws a panel at the island's level even on a full-screen Space, so Kizami hides the island itself. The signal is that a display in full screen loses the wallpaper and Finder desktop windows, which `CGWindowListCopyWindowInfo` lists with no permission. The check runs on every Space change, display change and wake.

## Permissions and network

| What | Needs |
|---|---|
| Artwork and media buttons | Automation (Music, Spotify) |
| Next event | Calendars |
| Dock badges, Shortcuts tab, Kanji tab | Accessibility |
| Weather | network: Open-Meteo |
| Interests, live score | network: ESPN's public JSON, the fixed ICS feeds of F2 (`files-f2.motorsportcalendars.com`), WEC and IMSA (`calendar.google.com`), plus the ICS links the person pastes |
| Do Not Disturb during focus (opt-in) | two shortcuts the person creates, run with `shortcuts run` |
| Browser play/pause, pasting from Copied | Accessibility |
| Camera mirror | Camera |
| Downloads | the Downloads folder |
| Reminders | Reminders |
| Headphones connected | Bluetooth |
| GitHub | the `gh` CLI the person logged in (Kizami never sees the token) |

Each one is optional, and the rest keeps working without it. Network calls use:
- HTTPS only, with a timeout and a size cap;
- redirects checked before they are followed;
- an ephemeral session.

Content never goes to the log: titles, folder names, the city, teams, app names and badge counts. Only counts and timings do.

Copied text stays in memory only. Copied, Downloads, GitHub, Reminders, Headphones and urgent-over-full-screen are off until the person turns them on.

## Energy

SwiftUI draws the island on the CPU, and every animation frame redraws all of it (text, artwork, the outline). So:
- nothing animates forever while the island is closed: a continuous decoration (the equalizer) is a Core Animation layer, which runs in the window server;
- what changes every second (the timer in the wings) changes without an animation;
- a source only writes an observed property when something on screen changes (`SessoesClaude.mesmasNaTela`).
- the open content is laid out once at its final size and the shape only reveals it as it grows; content transitions fade instead of blurring. Letting the grid follow the spring's width relaid it every frame, and `.blurReplace` blurred the whole island: together they were about half the CPU of opening.

- what is read from outside only while it's on screen: the player position once a second only while the music is expanded (`Janela.acertarProgresso`), the visible month only while the calendar is expanded (`Agenda.mostrar`);
- an important notice leads the wings for its first 2 minutes only, flipped by one scheduled Task (`Mural.importante`), not by polling.

Home is a grid decided by one pure rule, `Painel` (in `Geometria.swift`): the hero card, the notices, widget pairs and the tray, with the height of each row. When the grid would grow past `alturaMaximaEmPe` (280 pt) it goes from 2 tracks to 4: each wide card sits beside a widget pair and the rest go in pairs, and both halves of a line take the taller one's height, so the corners line up instead of the island running down the screen. `painelAtual` builds it from the sources, and both `tamanhoAberto` and `InicioEmGrade` read it, so the drawing and the hover zone still agree. Cards are plain fills, not glass: following the HIG, Liquid Glass is for controls (the tab pill, the shortcut buttons); over pure black the glass had nothing to reflect and read as flat grey, and over the glass island it would be glass on glass. Glass and the springs (`Visual.swift`: `Movimento`, `Tipo`, `.cartao`, `.vidroDeControle`) live in one place. Every widget answers a click: the calendar, music, weather (next hours), Claude (the sessions) and the sports box (next events of a source) expand in place through `Expandido`; Reminders and Mac open their app or System Settings. An expanded item (`EstadoIlha.expandido`, `expansaoAtual`) feeds `tamanhoAberto`, so the drawing and the hover zone still come from the same function.

Measure with `top -l 7 -s 10 -pid $(pgrep -x Kizami) -stats pid,cpu,idlew,power` and `sample`. With music and a timer on: ~0.7% CPU.

## Tests

`make teste` builds `Tests/*.swift` with the pure parts of the sources into one executable that prints `ok` / `FALHA`. The pure parts are:
- geometry, priority, validation and the command line;
- reminder windows, ESPN and ICS parsing;
- the full-screen rule, the battery and badge decisions, Kanji's shortcut and skill parsing.

The parts that need the real Mac are checked in the installed app, through the log:
- microphone, camera, Dock, EventKit;
- the window list.

```bash
/usr/bin/log show --last 5m --predicate 'subsystem == "io.github.henriquebap.kizami"' --style compact --info
```
