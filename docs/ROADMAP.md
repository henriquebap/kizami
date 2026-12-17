# Roadmap

Kizami stays on public APIs, so every feature below says what macOS allows and what it costs in permissions. Status as of November 2026, macOS 27; items marked *to validate* still need a test on the current macOS.

## v0.1 (done)

- One island per display, hugging the notch (or the top center on displays without one).
- Activities from other apps and scripts (`Kizami enviar`, distributed notifications).
- Closed → "arrived" line → open list on hover, with spring animations.

## v0.2 (done)

- File tray: drop files on the notch, drag them out, AirDrop them. In memory only.

## v0.3 (done)

- The island is always visible, resting around the notch.
- Now playing: which media app is playing (Core Audio process list, no permission), title and artist from Music and Spotify notifications, artwork through AppleScript (Automation).

## v0.4 (done)

- Previous / play-pause / next for Music and Spotify on the open island; a paused player stays on the island for up to 15 minutes.

## v0.4.1 (done)

- The island hides on a display that is in full screen (video, game, presentation). Dropping `.fullScreenAuxiliary` wasn't enough: at the island's window level macOS still draws it on a full-screen Space (seen with YouTube in Chrome). The working signal is that macOS takes the wallpaper and the Finder desktop windows off a display in full screen; Kizami checks the window list on every Space change.

## Plan from v0.5

Kizami is the more flexible sibling of Kanji: it may call **named network services that need no key** (Open-Meteo, ESPN's public JSON, ICS feeds the person adds) and ask for **one opt-in permission per feature**. What stays: no third-party dependencies, public APIs only, content (event titles, session names, scores) never in logs.

### Shared groundwork (built with the first phase that needs it)

| Piece | What | Why |
|---|---|---|
| **Settings window** (done: city) | City, interests, one toggle per module | |
| **Reminder schedule** (pure) | From an event's start: "this week", "tomorrow", "in 1 hour", "in 15 min" → activities in the `Mural` | Calendar and interests use the same rule; tested like `Geometria`. |
| **Priority queue** (done) | Activities carry `prioridade` (`baixa`, `normal`, `alta`, `urgente`). The island sorts by it, then by arrival; full, it drops the least important. Up to three notices drop together, and the closed wings show up to three icons. `baixa` joins without dropping the island. | `Mural.antes` is the whole rule. Activities still beat music in the closed wings. |
| **Urgent over full screen** | Optional: a meeting about to start or a Claude permission prompt still shows on a full-screen display | Needs a second panel that does join full-screen Spaces; off by default. |

### v0.5: Claude sessions (done)

| What | How | Permission |
|---|---|---|
| Running sessions, each with its folder and state (working, needs you, done) | Claude Code hooks (`SessionStart`, `UserPromptSubmit`, `Notification` with `permission_prompt` / `idle_prompt`, `Stop`, `SessionEnd`) run `Kizami claude`, which reads the hook JSON from stdin and posts it | none |
| "Needs you" alert, with the closed wings pulsing | `Notification` hook | none |
| Click a session to jump to it | Activate the app that runs it; a deep link to a desktop-app session is *to validate* | none |

Only `session_id`, the folder name and the state cross over; never the prompt or the reply. Answering a permission prompt from the island is not possible: Claude Code has no public way in.

### v0.6: Today (calendar and weather) (done)

| What | How | Permission |
|---|---|---|
| Next event on the open island; alert 15 min before; "Join" button when the event has a Meet / Zoom / Teams link | EventKit | Calendars (full access) |
| Temperature and today's forecast | Open-Meteo (`api.open-meteo.com`, no key), city typed in Settings (Open-Meteo geocoding), refreshed every 30 min | none (network) |

WeatherKit needs a paid developer account, and Core Location would ask for location for a city the person can type once.

### v0.7: Interests (the "external calendar") (done)

Events the person follows but doesn't keep in their calendar (Buffalo Bills, F1, a football club):

| Source | How | Notes |
|---|---|---|
| Teams and leagues | ESPN's public JSON (`site.api.espn.com/apis/site/v2/sports/{sport}/{league}/teams/{team}/schedule`, F1 at `racing/f1/scoreboard`), no key | Undocumented and could change without notice; one source file, easy to swap. Covers NFL, NBA, F1 and the Brazilian league. |
| Anything with a feed | ICS URL pasted in Settings; a small `VEVENT` reader (`DTSTART`, `SUMMARY`) | No dependency. |
| Reminders | The shared schedule: the week's list, the day before, 1 hour before | |
| Live score (v0.10) | The ESPN scoreboard (`?dates=` the game's day) every minute, only in the 5 h after a followed game starts | One game at a time; not F1 |

### v0.8: Apps and the Mac (done; timer and browser media keys in v0.10)

| What | How | Permission |
|---|---|---|
| Unread counts (WhatsApp 3, Mail 12) | The Dock's badges through Accessibility | Accessibility |
| Which app is using the mic | Core Audio `kAudioProcessPropertyIsRunningInput`, the same process list as "now playing" | none |
| Camera in use | CoreMediaIO `kCMIODevicePropertyDeviceIsRunningSomewhere` (that it is, not which app) | none |
| Battery low / charging | IOKit `IOPSNotificationCreateRunLoopSource` | none |
| Kanji is transcribing (done on Kanji's side: id `kanji-transcricao`) | Kanji posts `io.github.henriquebap.kizami.enviar` | none |
| Kanji's transcription progress and "ready" (ring from `progresso`; a click on the finished one posts `io.github.henriquebap.kanji.abrirTranscricao`) | Kanji posts `progresso` on `io.github.henriquebap.kizami.enviar` | none |
| Transcribe the copied link (Kanji tab) | Kizami posts `io.github.henriquebap.kanji.transcreverLink`, `object` = the link; shown only when Kanji's Info.plist has `KanjiRecebeLink` = true | none |
| Timer | Kizami's own state, set from the open island | none |
| Media keys for browsers (YouTube) | Post the system media-key events | Accessibility |

### v0.9: The open island as a menu (done)

- Tabs at the top of the open island: **Home**, **Shortcuts** and **Kanji**, plus a ⚙︎ that opens Settings.
- **Shortcuts:** the Mac's shortcuts in one click, with the keys written under each one (screenshots, Mission Control, emoji, lock).
- **Kanji:** dictate, transcribe the Mac's audio, open Kanji, and one button per Kanji skill. They are Kanji's own global shortcuts, read from its settings and sent as key events.
- **Click an activity to open it:** the Claude session's app, the game's ESPN page, the meeting, the Dock app. Only Kizami's own sources get an action; activities from outside only show.
- **Clear:** a Clear button for every activity, and a ✕ on the row under the cursor.
- **Interests side by side:** the next event of each followed source, up to three.

### v0.10: The first ideas (done)

- **Live score** in the closed wings and the Interests row; "Game over" notice at the end.
- **Rain alert:** Open-Meteo `minutely_15` precipitation, refreshed every 15 min; one notice per rain episode.
- **Timer / pomodoro:** a Timer tab, the countdown in the closed wings, the focus → break cycle by clicking the notice. No sound yet.
- **Today tab:** the rest of the day's calendar.
- **Browser play/pause:** the system media key, for players without AppleScript.

### v0.11: The second batch (done)

- **Copied:** clipboard history in memory only (10 texts, password-manager types and key-like text filtered), click to paste. Off by default.
- **GitHub:** CI failed / review requested on your PRs through the logged-in `gh` (one GraphQL query every 5 min, read only). Not a new service Kizami talks to: `gh` does. Off by default.
- **Downloads:** `.crdownload` / `.download` / `.part` in `~/Downloads`, size or percentage, then done with a click to reveal. Off by default.
- **Camera mirror:** `AVCaptureVideoPreviewLayer` in the open island from the Shortcuts tab; video only, off when the island closes.
- **Urgent over full screen:** the same panel, kept on screen only for an urgent notice from Kizami's own sources. Off by default.

### v0.12: Personalization (done)

- Tabs on/off and their order; the island opens on the first. Home always stays.
- Home sections can be hidden; a hidden section leaves the island and the height math together (`secoesAtuais`).
- The order of the closed wings (`Personalizacao.asa`); important notices always first.
- Timer: focus, break and up to 3 free timers in Settings.
- Apple Shortcuts: up to 6 chosen shortcuts as buttons in the Shortcuts tab, run with `/usr/bin/shortcuts run -- <name>`.

### v0.13: Daily use (done)

- Open at login with `SMAppService.mainApp` (Settings › General).
- The meeting countdown in the closed wings (`Asa.reuniao`, first by default; a saved order gets it at its default place).
- The timer saved in `timer.estado` and restored on launch; an end missed by less than 1 h still notifies.
- Images in Copied (PNG/TIFF, memory only, 10 MB each, 50 MB in all).
- Still open: new screenshots in `docs/` (they need the Screen Recording permission).

### v0.14: Depth (done)

- Opening the exact Claude session: the hook sends the tab's tty (`ttys003`, validated) and the click selects that tab in Terminal or iTerm2 through AppleScript. VS Code and the Claude app get the app only: their documented links don't pick the right window.
- Two live games at once (the wings alternate every 8 s) and the F1 top 3 from ESPN's scoreboard (`competitors[].order`; driver codes from the surname, since there's no abbreviation field).
- Energy: measured with `top` and `sample`, Kizami sat at ~33% CPU with music and a timer on. SwiftUI redraws the whole island on the CPU for every animation frame, so the equalizer moved to Core Animation, the closed timer stopped rolling its digits, and the Claude sessions only redraw on a visible change. Now ~0.7% CPU and ~1.5 wakeups/s.

### v0.15: UI and motion (done)

- **Glass inside a black island.** The island stays black, because it has to merge with the notch, like the Dynamic Island. The chips, cards and buttons inside become Liquid Glass (`GlassEffectContainer`, `glassEffect`). When an item expands, its glass morphs into the expanded shape (`glassEffectID`).
- **Motion.** One set of springs for opening, closing, content and expanding (`Movimento`), instead of one per view. The selected tab is a glass pill that slides between tabs, and the Home sections come in one after another. Reduce Motion is respected. The closed island stays at ~0.3% CPU with the glass.
- **Items that expand in place.** Clicking a chip grows it inside the island; clicking its header collapses it, and closing the island resets it (`EstadoIlha.expandido`).
  - **Calendar:** a week strip with a dot on each day that has events. Clicking a day shows all of its events, and you can switch between Week and Month.
  - **Music:** large artwork, elapsed and remaining time from the player's `player position` and `duration` (Spotify and Music), and a bar you drag to seek. The position is read once a second, and only while the music is expanded.
  - **Lyrics: not now.** Spotify doesn't expose lyrics. Music only has them for tracks that carry them, and an online lyrics service would be a new network service.
- **Claude notice you can dismiss.** The ✕ is always visible. A dismissed notice only comes back when the session changes state. After 2 min the notice leaves the wing and stays only in the list.
- **See-through open island** (Settings › Island › Background): below 100%, the open island turns into glass darkened by that much; closed, it stays black.
- **The date next to the temperature** ("Tue 17 · 24°").
- The artwork and the meeting dot moving from the closed wing into the open island (`matchedGeometryEffect`): done in v0.16.
- To test by hand: iTerm2 may start the shell under `iTermServer`, outside the `.app`; if so, the click finds neither the app nor the tab.

### v0.16

- **Home as a widget grid** (direction B, picked from three mockups). A pure rule (`Painel`) puts the most important thing in a full-width card on top: a Claude session waiting for you, then a meeting about to start (10 min before to 5 min after), then the music, else the calm day. Notices come next, then widgets in pairs (weather, next event, Claude, music, timer, reminders, next game, Mac, at most 6) and the tray. 380 pt wide, with 20 pt of black on each side.
- **Calm day** (the timeline from direction C in B's style): the date and temperature large, a line that answers "am I free?" ("Free until 14:30", "Daily in 8 min, then free until 14:30"), an 8 am–8 pm timeline with events in calendar colours, rain bands from Open-Meteo's hourly forecast and a now marker, and up to 3 events left today.
- **Look:** one ruler for every space (`Painel`: 20 pt margins on the sides and bottom, 10 pt between any two blocks, 12 pt inside every card, 14 pt corners concentric with the island's 34) and five type sizes (`Tipo`: 24 pt rounded numbers, 13 pt titles, 12 pt text, 10.5 pt captions, 10 pt uppercase labels); widgets are built from fixed-height rails (`Cabeca`, `Valor`, `Detalhe`, `Rodape`) so a label, number and detail line up with the neighbour's, and the three hero cards share one row (`LinhaDeDestaque`); cards as fills instead of glass (HIG: glass is for controls); the open island is darkened glass by default (70%); hover lightens a card, buttons shrink on press, a haptic tick on expand/collapse.
- **Colour of what's on top:** the album art's average colour (an 8×8 bitmap average, once per artwork) tints the music card, the wing's equalizer and the open island's 1 pt outline; a meeting uses its calendar colour, Claude orange.
- **Wing → card:** the artwork and the meeting icon fly from the closed wing into their card (`matchedGeometryEffect`).
- **Volume in the wing:** a Core Audio listener (read only) shows the level for 1.5 s when the person changes it.
- **Reminders** (off by default, Settings › Reminders): up to 3 from the Reminders app through EventKit, overdue and due today first (by due date), then undated (by priority); tomorrow onward stays in the Reminders app. Clicking marks one completed, the only thing Kizami writes there. Refreshed on `EKEventStoreChanged` and at the day change, no polling.
- **Headphones connected** (off by default, Settings › Headphones): when AirPods or other Bluetooth headphones connect, the island shows the name and battery ("L 80% · R 78% · case 55%", or the single battery). The connection comes from IOBluetooth's connect notifications, and the battery from one `system_profiler -json SPBluetoothDataType` run (fixed arguments, timeout, size cap). Asks for Bluetooth. Only listens: never connects, disconnects or touches the audio output.

### v0.17

- **Do Not Disturb during focus** (off by default, Settings › Timer): entering the pomodoro's focus runs the “Kizami Foco” shortcut, leaving it (end, stop, break or a free timer) runs “Kizami Fim do Foco”. The person builds both in the Shortcuts app with the Set Focus action, so which Focus turns on is theirs to pick. Pausing the focus keeps it on. A missing shortcut shows a notice on the island saying which one to create.
- **Sports box in pages:** one page per followed source (up to 5), a horizontal paging `ScrollView` (two-finger swipe) plus clickable dots; the time is the big number of each page, so it is never the part cut off.
- **Every F1 session:** ESPN's F1 scoreboard already lists FP1–FP3, qualifying, sprint and race. The box shows the next session with the race in its footer. Sessions get ids `f1s-…`, so the live score and the "Race over" notice stay on the race, and only the race sends reminders.
- Not on ESPN (checked 18/11/2026, `racing/imsa`, `wec`, `f2`, `motogp` answer 400): IMSA, WEC, F2, MotoGP. IndyCar (`irl`) and NASCAR (`nascar-premier`) are there.
- **F2, WEC and IMSA** (a Settings toggle each, `Categoria`): a new network decision (rule 8). Three fixed ICS addresses, read by the same ICS reader and `RedeInteresses.baixar` as a pasted calendar: F2 from `files-f2.motorsportcalendars.com` (the open-source `sportstimes/f1` project behind f1calendar.com), WEC and IMSA from public Google calendars kept by fans (`calendar.google.com`, the WEC one by Radio Le Mans), the ones sync2cal.com points to. Practice, qualifying and test titles become sessions: in the box, no reminders. Third-party calendars may stop being updated; the page then just leaves the box.
- **Porsche Cup Brasil:** no public calendar found (no ICS on the official site, ESPN, sync2cal or racingcalendar.net). Following it needs someone's ICS pasted in Settings.

### v0.18

- **Sports box up to 30 days ahead** (#10): the box shows the next event of each source within 30 days (it was 7, so F2 nine days out and WEC between seasons left it empty). Past a week the label is "Nov 27 06:00" (counted in calendar days), since a weekday alone would be ambiguous. Reminders are unchanged.
- **IndyCar and NASCAR Cup** (#11): `Categoria` cases backed by ESPN (`racing/irl`, `racing/nascar-premier`), parsed like F1. Their scoreboard has one competition per event with no `type`, so no sigla means the race. Live top 3 and the "Race over" notice, as in F1. Between seasons the scoreboard is empty, as with F1, and mid-season it holds only the current event, so the next race shows up once ESPN moves on (usually its week). Driver names with "Jr." keep the podium.
- **Porsche Cup Brasil and Stock Car** (#12): still no public calendar (official sites, ESPN, sync2cal, racingcalendar.net, GitHub, checked 18/11/2026). The way in is a calendar the person keeps (Google Calendar, public, ICS address pasted in Settings), explained in Settings. A pasted calendar now shows its own name (`X-WR-CALNAME`, read from the header only, cleaned, kept in memory) instead of its host, in Settings and as the label of its page in the box.
- **IMSA, one reminder per race** (#13): the IMSA calendar has an all-day event for the weekend and the timed race inside it. `Categoria.marcar` makes the all-day event a "Weekend" session (in the box, no reminder) when a timed race starts within 4 days of it; WEC, all-day only, is unchanged.
- **Do Not Disturb shortcuts in Settings** (#14): with the option on, Settings › Timer shows each shortcut as created, not created yet, or couldn't check (the list didn't answer, came back empty while Shortcuts syncs, or hit its cap). It reads `shortcuts list` through `AtalhosApple.recarregar` when Settings open and when the option turns on, plus a "Check again" button.

### v0.19

- **Home grows sideways:** past 280 pt of grid the open island goes from 2 tracks (380 pt) to 4 (730 pt) instead of running down the screen. Each wide card (music, notices, the day) sits beside a widget pair, the rest go in pairs, and both halves of a line share the taller one's height, so the corners line up. With little on it, the island is as before.
- **Every widget answers a click:** weather expands into the next 6 hours (symbol, temperature, chance of rain; the forecast now asks Open-Meteo for two days and the hourly weather code, so the night still has hours ahead); Claude expands into the session list, each row bringing its session forward; the sports box expands into the next 5 events of the source on screen, the ones with an ESPN page opening it; Reminders opens the Reminders app; Mac opens System Settings › Battery. Every clickable card lights up under the cursor.

### v0.20

- **Transcribe a link from the island:** the Kanji tab has a "Transcribe link" button next to "Transcribe the Mac". It sends the link you copied to Kanji (`io.github.henriquebap.kanji.transcreverLink`), which downloads only the audio and transcribes it on the Mac. The island takes no keyboard (rule 3), so there is no field: the link is what's on the clipboard, validated like Kanji's own `Link.validar`. The button shows only when Kanji's Info.plist has `KanjiRecebeLink`.
- **Progress you can see:** an activity can carry `progresso` (0 to 1): a ring around its icon in the wings and the list, and the percentage with rolling digits. Sending again with the same id and title only moves the ring, without dropping the island down again.
- **Ready, and where:** Kanji's finished transcription drops down as "Transcript ready", and a click asks Kanji to open it (`io.github.henriquebap.kanji.abrirTranscricao`), a fixed action that reads nothing from the payload.

### v0.21

- **Other cities** (up to two, Settings › Other cities): a Home widget each with the local time, the temperature and the difference from your time zone. Built on v0.18 and left uncommitted, so v0.19 and v0.20 shipped without it.
- **Orders (iFood and others):** `Kizami entrega --app iFood --texto …` reads the order's stage and expected time from a notification's text. The app keeps the order: the ring moves every minute towards the expected time and never goes back at a new stage, and a notice says when the time has passed. `--minutos` gives an estimate when the text has no time. The text comes from a Shortcuts automation the person creates (macOS 27's notification trigger), so Kizami reads no notifications and calls no new service.
- **Courier position: no.** iFood has no public API for customers; the unofficial way uses the account's session tokens on undocumented endpoints (rule 8).
- *To validate* with a real order: that the trigger fires on the Mac for the iPhone's notifications, the exact phrases (`Entrega.frases` holds likely ones) and whether the text carries the time. If it doesn't, check whether the iPhone's Live Activity in the Mac's menu bar exposes it through Accessibility.

### Next

Later: Kanji's live mic level (it needs Kanji, which would post a level, never text, on the existing protocol), new screenshots in `docs/`, and focusing a session in VS Code or the Claude app if a link that picks the right window gets documented.

## Ideas (not scheduled)

Ranked by value for daily use against the work it takes.

| Idea | How | Cost |
|---|---|---|
| Kanji: live level of the microphone while dictating | Kanji posts a level (never text) on the existing protocol | medium (both apps) |

## Not possible with public APIs

- **Other apps' notification text** (WhatsApp, Slack, Messages). macOS has no API to read another app's notifications, and macOS 26.3 moved the Notification Center data to a protected location (CVE-2026-20648). Reading the banners through Accessibility is fragile. What is possible: the unread *count* from the Dock badge (v0.8), any app or script that wants to show up can send an activity to Kizami, and, since macOS 27, a Shortcuts automation the person creates can pass a notification's text along (v0.21).
- **Lock screen island.** Needs the private SkyLight framework.
- **Replacing the volume / brightness HUD.** Hiding the system indicator needs to intercept media keys (Accessibility) and breaks between macOS versions. What is possible (v0.16): reading the default output's volume and mute through Core Audio listeners and showing the level in the wing for a moment after the person changes it. The system indicator still shows; brightness has no public read API on Apple displays.
