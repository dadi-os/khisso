# Khisso

Khisso is dadi's app for iPhone and Apple Watch (shown as dadi; khisso is the internal name), and the network layer that joins the phone to dadi. It is the phone's own product: the device that is always on you, and what the watch and later wearables tether to. The Mac, Windows and Linux use thaali. See the Khisso and dadi Tunnel specs.

The network layer runs dadi's Tailscale node against the box's Headscale, so the app never touches networking itself. On iOS it is the engine inside the dadi packet-tunnel extension (the OS lists it as a VPN named dadi) or, for builds signed without the Network Extension entitlement, an in-app node that only the app's own traffic uses. The watch has no node: the iPhone app relays for it. Desktops are thaali's, which runs the stock `tailscaled` itself.

## Dependencies

- Headscale on the box (the control server in each setup code).
- Tailscale `v1.82.0` (`tailscale.com`), used as a library: `ipn/ipnlocal`, `wgengine`, `ipn/store`, `wgengine/router`, and `tsnet` for the in-app node.
- MarkdownView `3.0.0` (`github.com/LiYanan2004/MarkdownView`, MIT, on swift-markdown with Highlightr and SwiftMath) renders agent messages on the iPhone: CommonMark and GitHub tables, task lists, strikethrough and autolinks, LaTeX math (`\(…\)`, `$$…$$`, `\[…\]`, and `$…$` only when it reads as LaTeX, by thaali's rule, so prices stay prices), highlighted code, links, images and SVG, matching thaali's Streamdown. The watch does not link it (it cannot typeset math there); its previews, and the list's, read math as Unicode.
- Apple: NetworkExtension, with an app signed for the Network Extension entitlement that embeds the extension. The in-app node needs no entitlement. WatchConnectivity between the iPhone and the watch.

## Layout

```
khisso/
  internal/node/      the node on a packet-tunnel extension's utun: Start, Status
  internal/inapp/     the in-app node: tsnet, a loopback CONNECT proxy to *.dadi, MagicDNS lookups
  internal/utun/      finds the extension's utun descriptor
  cmd/dadi/           C interface, built into Dadi.xcframework
  apple/              DadiTunnel Swift package: the packet-tunnel provider
  app/                the dadi app for iPhone and its watch app (XcodeGen project.yml)
    Dadi/Types/       shared contracts: Hath, Yaad timeline, Ghar, Chaavi and Nas, Hath's agent presence (AgentState, Presence, Standing, AgentThought: read from Hath, never derived on the phone), plus values derived from the contracts (LightPreset)
    Dadi/Design/      tokens only: type scale (text styles, Dynamic Type), 4 pt Spacing, radii, motion with Reduce Motion read in one place, haptics; the field and reveal
    Dadi/Core/        API clients (one per service) and ReconnectingStream, Connection (setup code, in-app node), the watch link, orientation, the Inbox upload
    Dadi/Components/  shared views in role folders: Agent, Controls, Files, Markdown, Sheets, States, Surfaces, Tasks, Thread (composer, camera), Toast
    Dadi/Stores/      @MainActor domain stores that own their client, load state and stream: Threads, Agents, Planner, Ghar, Chaavi, System, Files; EventRouter applies Hath's events; DomainStores builds them once and places them in the environment
    Dadi/Features/    one folder per domain, composing components and reading stores: Join, Dadi (Agents list, router dock), Thread, Agent, Planner, Ghar, Chaavi, System, Watch (the relay); no feature uses another
    Dadi/App/         the shell that assembles the features: DadiApp, Home (the tab bar and each tab's navigation stack, the Agents stack or split view, toasts), the dock accessory; nothing below it uses it
    DadiWatch/        the watch app: Talk to Dadi, Today, Agents, Box (no complications)
    DadiTests/        unit suites, Architecture (the layout rules, read from the sources) and Harness (the screenshot scenes over stubbed services)
    DadiUITests/      ScreenshotTour, a read-only UI tour for a device
  scripts/            build-xcframework.sh
```

### Packages

DadiDesign and DadiCore as local Swift packages were measured and not adopted (`khisso-tools/measure-build.sh`, M3 Air, simulator, 2026-11-28). A clean build of the one target takes 28 s with a peak of 570 MB resident; with nothing changed 4 s; after a value-neutral edit to `Design/Spacing.swift` 8.7 s (one Swift file recompiled), to `Core/API/ReconnectingStream.swift` 6.9 s (two) and to a feature file 5.6 s (two). Incremental builds already recompile one or two files, so a module boundary has nothing to save, and it would cost a `public` on every token and client, the asset-catalog colours moving into package resources shared with the watch, and `Connection` pulling the Go xcframework into the package graph. The boundaries a package would enforce are enforced by `ArchitectureTests` instead: Design, Types and Core use nothing from Components, Stores, Features or App; Types and Core import no SwiftUI; nothing below App uses it; no feature uses another; and only stores hold a client.

## Capabilities

Derived from the current code under `app/` (read-only audit, 2026-11-28); paths are relative to `app/Dadi/` unless they start with `DadiWatch/`, `DadiTests/`, `DadiUITests/` or a repo path. The flat form is `planner-ui-2026-11-15/capabilities-khisso.md`. Rows were read in source, not run.

### Shell, tab bar, navigation bars, routing, orientation

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Five-tab dock | Switch Agents, Planner, Ghar, Chaavi, System in the system tab bar (liquid glass); it minimises on scroll down on the tab roots and on scroll up in a thread (read upwards into its history); the Agents tab badge is the sum of unread replies | App/PhoneHome.swift (dock, chatsBadge) | Hath GET /threads (unread) | - |
| Tab re-select | Re-tap the open tab: a sub-state returns to its root (Agents list, Chaavi everything, Ghar everywhere, System overview, Planner Timeline/Day/today), a root scrolls to top or to now | Components/Chaavi/ChaaviTypeIcon.swift | ChaaviTypeIcon, the one table of Chaavi item type to SF Symbol, and ChaaviTypeTile, its fixed-frame tile | Chaavi rows, detail, filter, tab |
| Components/Controls/TabReselect.swift; PhoneHome.reselected | - | - |
| Navigation bars | Every page has a real navigation bar: a large title on Agents, Ghar, Chaavi and System, an inline period title on the Planner and an inline agent name in a thread; each page's controls are its toolbar (filter and jump menus, Today, Go to date, Someday, New item, Agent details) and the system scroll-edge effect sits under it. There is no side drawer | App/PhoneHome.swift; App/AgentsTab.swift | - | - |
| Thread title | A glass capsule in the bar with the agent's orb (32 pt) and its full name, as Thaali's one-line thread header, no chevron (a tap on a plain view, not a toolbar button, so the system adds no title disclosure); one tap opens the agent sheet. Beside it the system back button and one search button | Features/Thread/ThreadHeader.swift; Features/Thread/ThreadView.swift; App/AgentsTab.swift | Hath GET /agents | - |
| Orientation | Every page of Home turns to landscape (both directions; the one pure policy is `OrientationPolicy.mask(for:)`); the join and connecting screens stay portrait. Rotating changes only the layout, never the tab, the open thread, the drafts, the Planner's route or an open sheet: state lives in the stores and in the page's own view state, and the same native tab bar stays at the foot in both orientations and minimises on scroll; in landscape its Talk to Dadi accessory is off (it would stack a second bar, about 130 pt of 440 in all) and Talk to Dadi is a mark beside the menu button, so the chrome at rest costs one bar, about 69 pt. At accessibility text sizes a page keeps its portrait layout, because its landscape panes cannot fit. A sheet and the in-place camera turn with the scene | Core/AppOrientation.swift; App/PhoneHome.swift (wide); Components/Layout/LandscapeLayout.swift | - | - |
| Agents stack | In portrait a navigation stack: a tile or a row opens its thread (a row is a navigation link, a tile sets the same selection; read first when it is not held, so it never opens empty), the system back button and edge swipe pop; the open thread is kept while another tab is open | App/AgentsTab.swift; App/PhoneHome.swift | - | - |
| Marks legend | No filter menu (Ankur wants Now and the list always); search is the bar's one glass button. What the Marks Mean opens the legend from a tile's hold menu: Working, Waiting, Unread replies and Idle, each beside the mark itself. Retired Agents is gone with the conversation-only list (Thaali's rail has no retired list); a retired agent Hath still lists a conversation for stays in the list | Features/Dadi/PresenceLegend.swift; Features/Dadi/AgentHoldMenu.swift; Features/Dadi/AgentGroups.swift; App/AgentsTab.swift | Hath GET /threads, GET /agents | - |
| Agents landscape | Where the width is regular (the Pro Max turned to landscape) the tab is a system split view: the list in the sidebar with the open thread selected, the thread in the detail with its status pill and its composer at the foot; Choose an agent while none is open | App/AgentsTab.swift; Features/Thread/ThreadView.swift (docked) | Hath GET /threads, /agents/:id/messages, POST /messages | Choose an agent; the list's own states |
| Offline shell | After being online, Home stays on screen, dimmed slightly, under one quiet reconnecting state read from the Connection state alone: a small pulsing mark in the top bar area for the first 8 s (no text, no button), then a quiet Reconnecting… line with Retry, and the error card with Try again if the node cannot start. The full-screen connecting view is only for the first connection. The dock bar dims and cannot open | App/DadiApp.swift; Core/Connection/ReconnectPresentation.swift; Components/States/ReconnectIndicator.swift; Dadi/RouterDock.swift | Hath GET /health (poll, 10 s online / 1 s connecting) | pulse; reconnecting line; failure card; no cached data across launches |
| Hath event stream | Threads, unread, agent presence (`agent_presence` replaces the agent's `presence`), the working agent's newest thought (`agent_thought`, kept for its step while it works), live counts and router runs follow Hath live; stream reopens on foreground with 1 s to 30 s backoff and reloads on each connect | Stores/EventRouter.swift; Stores/ThreadsStore.swift; Stores/AgentsStore.swift; Core/API/ReconnectingStream.swift | Hath SSE GET /events: message, thread_read, wake_started, wake_activity, wake_ended, schedules_changed, router_started/finished/failed, agent_presence, agent_thought | logged on each drop; toast on side problem |
| Service change streams | Planner, Chaavi, Ghar and System reload when their service announces a write; counters also bump on every reconnect | Stores/PlannerStore.swift; Stores/ChaaviStore.swift; Stores/GharStore.swift; Stores/SystemStore.swift (each follows its client's change stream); Core/API/ReconnectingStream.swift | Yaad /events, Chaavi /v1/events, Ghar /changes, Nas /events (SSE) | logged on each drop |

### Onboarding, join, connecting, forget, reconnect

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Scan setup code | Point the camera at the QR from dadi devices add NAME --qr; accepted code celebrates then joins; flashlight button for dim screens | Features/Join/JoinView.swift; Join/QRScanner.swift | setup code (base64 JSON: control URL, preauth key, device name); in-app node | camera permission asked once; invalid code shows reason |
| Paste setup code | Paste the code from the clipboard when there is no camera or scanning is declined; Scan the code instead switches back | Features/Join/JoinView.swift | same | empty / unreadable / missing-field messages (SetupCode.Failure) |
| Setup code storage | Code is saved in the data-protection Keychain, this device only; a pasted code replaces the node state so the key registers a fresh device | Core/Connection/SetupCode.swift; Connection.join | Keychain | Keychain error surfaced |
| Connecting screen | Breathing wordmark while the node logs in and Hath answers; the shared error card says why dadi cannot be reached, with Try again | Features/Join/ConnectingView.swift | Hath GET /health through the in-app node (CONNECT proxy to *.dadi) | connecting; error card with node detail |
| Forget this device | After a delay of still connecting, Forget this device appears and confirms; it stops the node and deletes the code and node state. Reachable only from the Connecting screen | Features/Join/ConnectingView.swift; Connection.forget | local only | confirmation dialog |
| Automatic reconnect | Node restarts when it failed to start or Hath has been quiet a minute; a foreground return checks at once and restarts a suspended node on the first miss, while Home stays on screen under the quiet reconnecting state; the service clients share one Transport (Core/API/Transport.swift) whose session Connection swaps when the node is replaced, so stores, views, navigation and drafts keep their identity and reload when the streams reconnect; online forgives missed checks | Core/Connection/Connection.swift (watch, refresh, check) | Hath GET /health | connecting / failed(message) / online states |
| In-app node | Tailscale node inside the app (no Network Extension entitlement needed); only *.dadi and 100.64.0.0/10 are proxied | Core/Connection/InAppNode.swift; internal/inapp | Headscale via control URL | failed(message) retried |

### Home (the phone's home surfaces)

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Home shell | Home is the five tabs, each a navigation stack (Agents a stack or a split view); there is no widget grid or dashboard page | App/PhoneHome.swift; App/HomeView.swift | - | - |
| Agents entry | Agents tab, titled Agents in the bar beside the search glass button: exactly the conversations Hath lists (GET /threads, as Thaali's rail), so an agent Ankur and it never messaged is not here even while it works. The Now grid holds the ones working, waiting or with unread replies (working, then waiting, then unread; tiles resize by count, springs on reflow; there is no grid and no placeholder while nobody is live: the page is then the plain list, and the Idle N header shows only under a grid. An agent that becomes live pins itself, flying from its row into the grid (the tile and row matched by position, with a spring), and unpins back into its place in the list; under Reduce Motion it cross-fades): glass orb, full name (no rings, dots, badges or counts on tiles: the status line carries the state, "N unread" for an idle agent with replies; Ankur dropped the waiting ring and the status dots as useless once the lines say it) and one status line in the name's size (Hath's activity or the live thought, else Working, beside the three flowing dots while working; Waiting with no mark; a stopped agent looks idle). Then Agents N, everyone else, drawn straight on the field as Thaali's rail (orb, name and one preview line and time in one text size, the name semibold). The page paints the agents and threads Hath last listed on this phone (kept on disk, HathCache) at once and refreshes in place; only a phone that has never listed them shows a spinner. Needs your input and Blocked are not shown anywhere (Ankur, Nov 1: dadi just does things and messages him when it needs him; such a message is simply unread) | Features/Dadi/AgentsView.swift; Features/Dadi/NowGrid.swift; Features/Dadi/PresenceTile.swift; Features/Dadi/AgentRow.swift; Features/Dadi/AgentEntry.swift; Core/API/HathCache.swift | Hath GET /threads, GET /agents, SSE agent_presence, agent_thought | spinner on a first-ever launch; No agents yet; Try again on error; no-match |
| Planner entry | Planner tab (see Planner) | Features/Planner/PlannerPage.swift | Yaad | loading skeleton; empty; stale banner offline; error card |
| Ghar entry | Ghar tab (see Ghar) | Features/Ghar/GharPage.swift | Ghar | skeleton; No devices yet; error label |
| Chaavi entry | Chaavi tab (see Chaavi) | Features/Chaavi/ChaaviPage.swift | Chaavi | skeleton; empty; error label |
| System entry | System tab (see System); Hath is shown there only as a service, there is no separate Hath page | Features/System/SystemPage.swift | Nas | skeleton; stale banner; error card |
| Talk to Dadi dock bar | The tab bar's bottom accessory, always on (never switched off, so it never pops): on a tab root it is Talk to Dadi's bar; in a thread it cross-fades (0.3 s) to the thread's bar, Message <agent>… or the start of its draft, whose tap opens the thread's floating composer (App/ThreadDockBar.swift); tap opens the router composer in place: the bar's content fades as the same capsule (dadi mark leading, words to its right) leaves the bar's measured frame (DockStage) and rises with the keyboard on one spring, narrowing while the plus fades in on its left; closing carries it back down onto the bar, and the bar's content returns when it lands (ComposerHost, which the thread's composer uses the same way with its thread bar; no bar, as in landscape, or Reduce Motion: a cross-fade); three states: ready (Talk to Dadi), routing (Dadi is routing… with the mark's arc turning, from router_started until router_finished, on any device), sent (opens the chosen thread). No Sent-to line under it: the thread opening says it | Features/Dadi/RouterDock.swift (RouterDockBar); Components/Brand/DadiMark.swift; App/DockAccessory.swift; Components/Thread/ComposerHost.swift; Components/Thread/DockStage.swift | Hath POST /router; GET /router (runs in flight) | dim and disabled offline; Dadi is routing…; Available when Dadi has finished routing |

### Planner

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Day | Glass week strip (a dot under a day with plans), on today the Now card (what is on in the plan's own tone with time left, progress, the next plan and Join; between plans, what is next on glass), the all-day band, then the day as a river: plans keep their true length and lanes on a 56 pt/h axis, a free stretch of 2.5 h or more folds to one "Free · 4 h" band (30 min stay open beside each plan, 45 before and 60 after Now), Now line and a glass Now button when it is off screen, and Due: the day's open tasks with rings, a past-due button to the Checklist. Accessibility text sizes draw it as a list of full-width plan cards with Free lines and a Now marker. Swipe the empty day to move a day; pull to refresh; opens at Now | Features/Planner/DayView.swift; DayGrid.swift; TimeAxis.swift; DayRiver.swift; DayDue.swift; NowCard.swift; WeekStrip.swift; AllDayBand.swift; NowLine.swift | Yaad POST /planner/plans, POST /planner/tasks | loading skeleton; empty ("Nothing planned"); stale banner offline; error card |
| Week (landscape only) | Chosen from the title menu. Seven day columns from Monday on a shared scroll with pinned day headings, all-day text, +N more, arrows to neighbouring weeks; full screen | Features/Planner/WeekView.swift; WeekLayout.swift; PlannerPage.swift | Yaad POST /planner/plans, tasks | loading skeleton; empty; stale banner offline; error card |
| Day (landscape) | A one-line glass week strip, the all-day band and the folded day at 44 pt an hour on the left (60 percent) and, on the right, what is on now and next side by side over the Checklist, so the day and its tasks read together | Features/Planner/DayLandscape.swift; NowNextCards.swift; PlannerLandscape.swift | Yaad POST /planner/plans, tasks | as Day and Checklist |
| Month (landscape) | The month grid on the left and the chosen day's agenda on the right, side by side instead of stacked | Features/Planner/MonthLandscape.swift; MonthView.swift | Yaad POST /planner/plans, tasks | as Month |
| Month | Pageable month grid on a glass card with plan marks and a late dot, the chosen day a tinted glass circle, the chosen day's agenda below, a glass Open day button jumps to Day; the grid holds at the largest standard text size so its numbers never cut | Features/Planner/MonthView.swift; MonthPaging.swift | Yaad POST /planner/plans, tasks | loading skeleton; empty; stale banner offline; error card |
| View switch | The title menu is the one place views are chosen: Day, Week (landscape only), Month, Checklist, in both orientations (the landscape segmented control is gone: the title menu is one place, costs no bar width, and a glass menu on the bar would have been a second route to the same four choices). The last view is remembered across launches (UserDefaults plannerView). Today goes back to today and scrolls to now | Features/Planner/PlannerPage.swift; PlannerView.swift; App/PhoneHome.swift (plannerViewKey) | - | - |
| Checklist | Today's tasks as inset cards floating on the field: n of m checked over a system progress bar, Past due, Today, folded Done, each group titled with its count; the SF Symbol ring ticks; swipe right ticks, swipe left messages the agent; hold copies title; ticked row settles into Done after 380 ms; Undo for 4 s | Features/Planner/ChecklistView.swift; ChecklistRow.swift; TaskTicker.swift; TaskLogic.swift | Yaad PUT /planner/tasks/done; POST /planner/tasks | ChecklistSkeleton; empty; stale; error card; tick failure banner puts the tick back |
| Go to date | A sheet from the bar's calendar button: what is on now and next (a tap opens today), a mini month with plan dots that opens the chosen day, Today; Someday is its own bar button, badged with its true count | Features/Planner/PlannerGoTo.swift; MiniCalendar.swift | Yaad POST /planner/plans | feed banner; error string |
| Plan sheet | Situation, Date, Time, Length, Local time, Where (opens Apple Maps, long press copies address), call row, Course, Kept by (the agent's avatar and name), Going, Attended, Notes | Features/Planner/PlanSheet.swift; KeeperName.swift | Yaad (read); Apple Maps | - |
| Attended | Attended or Didn't attend once a plan has started; shown at once, put back with a reason banner if not saved; tap the chosen one clears it | Features/Planner/PlannerActions.swift (setAttended); Components/Sheets/ActionRail.swift | Yaad PUT /planner/plans/attended | optimistic; attendedFailure banner |
| RSVP via agent message | Going or Not going opens the keeping agent's thread with Im going to or Im not going to TITLE on DATE ready in the composer; it never writes to Yaad | Features/Planner/PlannerActions.swift (tell, rsvpMessage); App/PhoneHome.plannerMessage | Hath (the user then sends POST /messages) | hidden for retired agents and sources |
| Message agent | Opens the keeping agent's thread from a plan, task, sheet or swipe | Features/Planner/PlannerActions.swift (messageOwner) | - | hidden when the agent is not active |
| Join links | Join call for plans whose address, title, body or notes carry a Google Meet, Zoom, Teams, Webex, Whereby, FaceTime, BlueJeans, GoToMeeting, Jitsi or Around link; long press copies the link | Features/Planner/MeetingLink.swift; PlanSheet.swift | link opened with the system | - |
| Plan long-press menu | Details, Attended, Didn't attend, Going, Not going, Message agent, Join call, Directions | Features/Planner/DayView.swift (PlanMenu) | Yaad PUT attended | - |
| Task sheet | Opens, Closes, Done, Course, Owner (the agent's avatar and name), Last confirmed; Mark done and Message agent | Features/Planner/PlanTaskSheet.swift; KeeperName.swift | Yaad PUT /planner/tasks/done | tick failure banner |
| Day card | Tap a Month or Week day: how far it is, plans, free time, tasks closing, rows with status, Open day | Features/Planner/DayCardSheet.swift | Yaad POST /planner/plans, tasks | loading; empty day |
| Someday | Full-height sheet, a grouped list not a board: Tasks as quiet rows (ring, title in up to 3 lines, the keeper's avatar, name and Checked Nd ago), identical titles folded into one counted expandable row, loose plans in their own section, search by title or keeper. A strip of day tiles (today to +6) and a date picker sit at the foot: long-press a row and drop it on a tile, or tap its Schedule then a tile, and Khisso sends the keeper agent `Please schedule "TITLE" for Fri, Nov 27.` as Ankur (Hath POST /messages through the Threads store, no composer); the row reads Asked AGENT to schedule · DATE and breathes until the task gains a close, a failed send comes back with a Retry toast, one task and day sends once for 10 minutes, a task nobody keeps says so. The ring ticks with a 700 ms strike, then collapses with an Undo toast. In landscape the sheet is two columns: the list, then the days as a grid of tiles | Features/Planner/SomedaySheet.swift; SomedayRow.swift; SomedayDock.swift; SomedayModel.swift; SomedayBoard.swift; Stores/SomedayAsks.swift | Yaad POST /planner/tasks (no close), plans; Hath POST /messages | skeleton; empty; no match; error card; stale banner and disabled strip offline |
| Read-only boundary | No create, edit, delete or reschedule of plans or tasks anywhere; the only writes are tick and attended | Features/Planner/ | Yaad | - |

### Agent threads, files in messages

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Agents list | Everyone not in Now on the field (newest message first): orb, full name, when it last wrote and one line of it (a stopped agent looks idle: the page has three states, idle, working and waiting); tap opens the thread, swipe left for details, hold for the peek (orb, name, state, when and the start of the newest message) and the same menu as a tile: Open Thread, Agent Details, Mark as Read (when unread), Stop (while working; asks first). Search is the system search in the bar's glass group; its close button ends the search (focus and presentation are tied, since minimized search only dropped focus) | Features/Dadi/AgentsView.swift; Features/Dadi/AgentRow.swift; Features/Dadi/AgentHoldMenu.swift | Hath GET /threads, GET /agents, POST /agents/:id/read (Mark read), POST /agents/:id/stop | spinner on first launch; no-match; error with Try again |
| Thread | Messages by day (quiet day marks), evenly spaced (ThreadSpacing: 20 pt between every block, bubbles and their times included; 12 pt between agent one-liners under two minutes apart): an agent message opens with its time (20 pt above and below it, after a day mark or a bubble too), and after another agent message that time sits on a 1 pt sage line fading out at 85 percent (ThreadLine colour, 320 pt at most) midway between the two; Ankur's bubbles keep their time under them; no names; 28 pt under the newest message inside the scroll content (plus the chip while it shows); agent text full width as markdown, Ankur's words in soft sage bubbles with thaali's padding; the thread hides the tab bar and owns its bottom (composer riding the keyboard, activity chip and scroll-to-newest button above it, text fading under both); the scroll-to-newest button is a real 0.4 s ease-out scroll that first stops any momentum and is moved frame by frame as a fling is (ThreadScroller), never an animated `scrollTo`, so rows the lazy stack measures on the way cannot slide across each other; id scrolls (quote, search, first unread) go through a ScrollViewReader, since a bound ScrollPosition re-evaluated the thread on every row passed; The bar's one search button searches the loaded messages: every match is washed in sage in the text (strongest in the current message; a matching agent message is drawn from its markdown as styled text while searching, since MarkdownView cannot mark a range), the foot shows "3 of 12" with older and newer buttons, and Close ends it. A thread opens at its first unread message. The ellipsis menu is gone: the header opens the agent sheet, which has Stop | Features/Thread/ThreadView.swift; ThreadScroller.swift; ThreadSpacing.swift; ThreadFoot.swift; ThreadHeader.swift; ThreadSearch.swift; ThreadMessage.swift; DayMark.swift | Hath GET /agents/:id/messages (whole history, no limit), POST /agents/:id/stop | empty text; loadError label; stop problem label; reloads on SSE reconnect |
| Markdown | CommonMark, GitHub tables, task lists, strikethrough, autolinks, LaTeX math (prices stay prices), highlighted code, images and SVG; links worded by host/path; long-press link preview | Components/Markdown/AgentMarkdown.swift; LinkFormat.swift; MathDelimiters.swift; View+ChatLinks.swift | - | - |
| box:// links | Messages carry files only as box:// links (Hath has no attachments). A link draws as thaali's does, the file's type icon (FileSymbol) before its name in the link ink, no chip; the link lines a message opens with sit at the top of Ankur's bubble in sage, above its quote; tap opens the viewer, hold offers Open, Copy link and Copy path; struck through with File removed when Nas answers 404, rechecked once a minute | Components/Files/BoxLink.swift; FileLink.swift (FileLink, BoxFiles, BoxLinkCopies); FileSymbol.swift; Features/Thread/ThreadMessage.swift | Nas GET /fs/stat | removed state |
| File viewer | A sheet: QuickLook for a file (PDF, images, text, Office); a folder lists its entries with type icons and sizes under a Home › Folder breadcrumb and opens each; each screen's bar has Share (the file: Save to Files, Open in) and a menu with Copy link and Copy path; hold a row for Open and the copies; File or Folder removed; Try again | Components/Files/FileViewer.swift | Nas GET /fs/stat, /fs/list, /fs/raw | loading; empty; removed; error with Try again |
| Link from box | The plus menu's Link from box opens the viewer in pick mode at this month's Inbox (the home when there is none): a selection circle on each row, a file row picks, a folder row opens, Insert puts one box:// link line per pick at the head of the draft | Components/Files/FileViewer.swift (pick); Components/Thread/AddPickers.swift; BoxLink.prepending | Nas GET /fs/stat, /fs/list | loading; removed; error with Try again |
| Reply (hold) | Press and hold a message: the system context menu lifts the bubble as its preview, or the agent text on the page surface, its first screenful when long: Copy, Copy as Markdown, Reply (quote card above the composer, sent as a blockquote), Share, Show activity (agent messages); tap a quote to scroll to the original (matched by opening words) | Features/Thread/ThreadMessage.swift (actions); ThreadView.swift (reveal); ReplyQuote.swift | Hath POST /messages | quote dismiss; original not in loaded history is a no-op |
| Thread composer | Talk to Dadi's floating composer without the dadi mark, opened from the dock's thread bar (it shows while composing or while a quote, staged files, a failed send or the camera wait; otherwise the list sits on the dock) (the shared `Composer` row: a split glass plus circle, the glass field capsule, the sage send circle) on the scroll view's bottom bar, so messages fade under it, that rides the keyboard and stays on screen (the tab bar steps aside, as in Messages); its plus menu leaves the keyboard up; a tap on the thread, a swipe down or a send lowers the keyboard, and the composer goes back into the dock bar it came from (ComposerHost, shared with Talk to Dadi); draft, quote and files survive leaving the thread; hidden while the thread's search has the keyboard | Components/Thread/Composer.swift (form .thread); Features/Thread/ThreadFoot.swift; ThreadDraft.swift | Hath POST /messages | sendError label; draft kept on failure |
| Router composer | Talk to Dadi over the page: Dadi chooses the agent; success opens that agent's thread when the Agents list is open, else toasts Sent to NAME (tap opens thread); failure keeps the draft, copies it to the clipboard and toasts | Features/Dadi/RouterDock.swift (RouterCompose); Components/Thread/Composer.swift; App/PhoneHome.sendToRouter | Hath POST /router | second send waits while routing; failure toast |
| Uploads to Inbox | Staged photos and files upload to ~/Inbox/yyyy-mm/ then the message carries one box:// link per file before the text; a retry skips files already uploaded; each tile shows progress and its own error; limit 8 per message | Components/Thread/Inbox.swift; Components/Thread/DraftFile.swift; FileStrip.swift | Nas POST /fs/upload | per-file upload state; failure keeps draft |
| Camera, photos, files | Plus menu (a system menu of sources; the field keeps the keyboard): camera (pinch zoom, double-tap flip, torch, single or several mode), photo library, document picker, Link from box; what the first three add uploads to the Inbox and is sent as links | Components/Thread/CameraPanel.swift; CameraModel.swift; AddMenu.swift; AddPickers.swift | - | permission and add-failure alerts |
| Activity chip | Above the composer, centred, as an overlay on the messages (Features/Thread/ThreadFloat.swift: it never changes the bottom bar's height, so the list does not re-lay-out when the button comes and goes): thaali's chip; the scroll-to-newest button, a plain 44 pt glass circle with a chevron, sits beside it in the same centred row at the same height (no shared glass, so the word and the chevron never draw over each other) and scales and fades in and out; it shows only while the newest message is more than one visible height away (hidden again under 0.9 of one), and only after Ankur has scrolled the thread with his finger: opening, loading, the first-unread jump, new messages, search and quote jumps never bring it by themselves. Working is ProcessingMark's three flowing dots (25 by 14, flow only) beside the lowercase word `working` in sage; waiting is a still, quieter pill that says only `waiting`; nothing at rest, stopped or overdue (those stay in the agent sheet and the Agents list). It never names a tool, thought or target. Rises in with the slow ease, leaves lower, the word cross-fades; Reduce Motion holds the dots at 0.3 of the flow. The agent's newest message carries Needs your input or Blocked | Components/Agent/ActivityChip.swift; ProcessingMark.swift; Thread/ThreadMessage.swift (standingTag); Features/Thread/ThreadFloat.swift | Hath presence | hidden at rest |
| Live updates | New messages from Hath append in order with a haptic; thread marks read through newest seq on every device | Features/Thread/ThreadView.swift; App/HomeView.swift (markRead) | Hath SSE message, thread_read; POST /agents/:id/read | reload on reconnect |
| Pinned host | Newest live browser and terminal of the agent as small previews above the thread; tap opens the task card, hold offers Open and Copy address; browsers re-read every 2 s | Features/Thread/HostPin.swift; PinnedTasks.swift | Nas GET /tasks, SSE /events, /browsers/:id/stream, /terminals/:id/capture | problem label |
| Dock behaviour | The dock (tab bar and its accessory) stays on screen in a thread too and minimises on scroll; only the accessory's content changes with the context; the keyboard covers it while composing; keyboard dismisses on tab change and interactive scroll | App/PhoneHome.swift; App/DockAccessory.swift; App/ThreadDockBar.swift | - | - |

### Agents

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Agent sheet | As Thaali's popover in its logic, laid out as an iOS sheet: one scroll view over a plain stack (no list, so every row and button is its own tap target), 20 pt sides, on the app's field held still (presentationBackground), so opening it does not brighten the screen; its cards are the near-white thin material with a rule hairline that Chaavi's rows use, and sage is only an accent (bullets, links, the running dot); no Done and no bar (the grabber, a swipe down, a tap outside at the medium detent or the VoiceOver escape closes it). Header: the 44 pt glass orb and the full name in a headline beside it on one line, the pair centred in the sheet (a long name wraps to a second line beside the orb, never cut), 24 pt under the grabber and 12 pt above the facts (the gap between cards). No state line anywhere in the header. Facts as Thaali's label/value rows (Now while working, job, So far, Waiting on, Stopped, asks, Told you, Saved, Checks back, Reports to, Last active, Created; no answer clock, no live thought); Stop only while there is something to stop; cards (sage fill) for helper tasks (only the active ones while any is, else the idle ones, never asleep or stopped, no toggle), routines and reminders, wakes and the charter; tap a parent or a message's counterpart to switch agent. It presents at once from the stores and AgentSheetCache and reads again behind them; only the header and facts follow live roster updates (the cards are Equatable and rebuilt only when their inputs change); helper tasks are read at most every 4 s while Nas reports changes. Dropped (approved): the situation line, the centred header, the Done button, Thaali's one-wake-open rule, the Open thread button (Ankur: no Open thread button in the Khisso popover; the thread opens from the Agents page's tiles, rows and hold menu) | Features/Agent/AgentSheet.swift; AgentHero.swift; AgentFacts.swift; AgentSheetCache.swift; Components/Popover/PopoverCard.swift; PopoverFact.swift; AgentBrief.swift; AgentLink.swift | Hath GET /agents, /wakes; Nas GET /tasks | ProgressView until the roster lists it; per-card skeleton, error and empty states |
| Wakes | Newest first by page with Load earlier (no insertion animation); each wake is a cheap summary row (reason, when, how long, counts, outcome with a still dot, error) that opens and closes on its own, any number at once, keyed by its id; nothing opens by itself. An opened wake reads its entries then (a still skeleton shaped by its counts while it loads) and builds them only while open: messages, model turns (their text through AgentProse, parsed off the main thread once per entry), Thinking and tool calls as their own disclosures (full result fetched on demand) and Hath notes. Opening grows the row under a clip (no cross-fade); Reduce Motion opens at once. Current call above the list while a wake runs; open and running wakes reread on wake events | Features/Agent/WakeTimeline.swift; WakeRow.swift; WakeBody.swift; WakeEntryList.swift; WakeCallRow.swift; WakeSkeleton.swift; OutcomeWord.swift; SheetDisclosure.swift; Components/Agent/WakeFormat.swift | Hath GET /agents/:id/wakes, /wakes/:id, /logs/:id; SSE wake_* | WakeSkeleton; empty; stale; read errors |
| Stop agent | Stop asks in a system confirmation dialog (Ends the run and its helper tasks; Stop or Keep going); Hath lists tasks it could not halt | Features/Agent/StopConfirm.swift; AgentSheet.stopAgent | Hath POST /agents/:id/stop | Stopping...; haltFailed lines; error text |
| Routines and reminders | In the agent sheet a card of plain rows (glyph, full title, "Next in 5h" or "Checks back in 2d"), each opening its own popover over the sheet (medium and large detents, grabber, no Done, the field held still behind near-white cards): the glyph and title centred in line; Next run (or Checks back) largest, with its clock, cadence and last run; What it does (the procedure, parsed once); Recent runs from the wakes the sheet already listed (age, how long, outcome); the agent; Cancel routine or Cancel reminder, confirmed in a system dialog (Keep), closing the popover on success and keeping Hath's reason in place on failure. Opens at once from what the sheet holds and follows its refresh. No editor; needs Hath (not built): pause or resume, edit, run now, a created date, run history past the listed wakes. Dropped (approved): the inline expanding routine rows | Features/Agent/RoutinesSection.swift; RoutineSheet.swift; RoutineFormat.swift; Components/Popover/PopoverHeader.swift; PopoverCard.swift; PopoverFact.swift; View+Popover.swift | Hath GET /agents/:id/routines, DELETE /routines/:id, /reminders/:id; SSE schedules_changed | loading; hidden when empty; failure text; cancel failure |
| Helper tasks | Rows with state capsule, purpose, location; tap opens the task sheet (an asleep task is inert) | Features/Agent/HelperTasks.swift; TaskRow.swift | Nas GET /tasks, SSE /events | error label |
| Task sheet | Facts and state, Pause or Resume, Stop task (confirms; halts through Hath and tells the agent); browser or terminal shown live | Components/Tasks/TaskSheet.swift | Nas POST /tasks/:kind/:id/pause, /resume; Hath POST /agents/:id/sessions/:task/halt | problem label; confirmation |
| Live browser and terminal (watch only) | Browser: H.264 stream in a window frame showing the active tab address. Terminal: last 400 lines following the end. Takeover is NOT supported on Khisso: there is no input path; the viewer cannot click, type, or send keys. What exists is watching, Pause or Resume, Stop task, and messaging the owning agent | Components/Tasks/BrowserView.swift; BrowserWindow.swift; H264.swift; TaskSheet.swift | Nas GET /browsers/:id/stream, /terminals/:id/capture | stream failure label |
| Charter | A card at the foot: Charter with its token estimate, opening to the whole text through AgentProse (parsed once, off the main thread) | Features/Agent/CharterRow.swift; AgentProse.swift; ProseBlock.swift; ProseCache.swift | Hath GET /agents (charter on the record) | - |
| Run-failed toast | A wake that ends failed toasts the agent's name; tap opens its sheet | App/PhoneHome.swift | Hath SSE wake_ended | - |

### Files

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| File viewer | See Agent threads: box:// links, the viewer sheet, Link from box | Components/Files/FileViewer.swift | Nas GET /fs/stat, /fs/list, /fs/raw | removed; error; loading |
| Nas file API | The only Nas file calls are stat, list, raw download and multipart upload; there is no file browser, search or tree entry | Core/API/NasClient.swift | Nas /fs/stat, /fs/list, /fs/raw, /fs/upload | ServiceError with service code |

### Chaavi

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Browse and search | An inset grouped list on the field's ground, rows on thin material so the bloom shows through. The large title is Chaavi; the list's header names what it shows (All items, a kind, a folder) with its count beside it. Rows are the item's type tile, its name and one line of metadata, never a secret and never a type caption: a login's username, else its site; a card's brand and expiry; a bank account's bank and kind; an identity's email or phone; an SSH key's fingerprint; a license's or passport's state or country and expiry; else when it was last updated. Items are favorites first then by name. One glass Vault menu in the bar holds everything the chips and folder rows did: All items, Favorites, each type the vault holds with its count, and the folders (a folder with folders under it is a submenu that opens it or goes deeper); while it narrows the page it turns prominent and names the choice. Search is the bar's search button, which expands into the field (it also suggests types); the plus is New item. The last folder and kind are remembered (search is the system search item in the bar's glass group beside the vault menu and New item; its close button ends it) | Features/Chaavi/ChaaviPage.swift; ChaaviList.swift; ChaaviMenu.swift; ItemRow.swift; FolderTree.swift; ChaaviStore.swift | Chaavi GET /v1/items, /v1/folders | redacted placeholder rows; empty vault with New item; no-match search; unreachable vault with Try again; error label over a stale list |
| Item detail | Sheet whose situation line names the kind, site and folder, then fact rows: username, masked password with reveal, one-time code with countdown, website, the type's own fields (card brand and expiry, bank, license or passport details), when it was updated. Then one smart copy control and open site. A tap on a row opens it | Features/Chaavi/ItemDetail.swift | Chaavi POST /v1/items/:id/reveal, /totp | error text |
| Face ID lock | Every reveal or copy of a secret asks Face ID or Touch ID, held 5 minutes. The gate beside the list's title shows it: Locked (tap asks Face ID now) or the minutes left with an open lock (tap locks at once, so Lock now is one tap). A plain field such as a username needs no Face ID | Features/Chaavi/VaultGate.swift; Stores/VaultLock.swift | LocalAuthentication | Refused message |
| Copy | Smart copy, in the sheet and in the row's press-and-hold menu. One secret (a password, a card number, a note) copies on a tap; a login that holds a password and a one-time code opens a small menu (Password, Code, Username); a code-only login copies the current code. The hold menu lists every copyable value of the item (password, code, username, card number, security code, account number, PIN, IBAN, SSN, license or passport number, private key, public key, routing number, email, note) and Reveal password (opens the sheet with it shown after Face ID), Open site, Star, Delete. Clipboard is local-only and clears after 90 s. Approved drop (Ankur, 2026-11-30): the per-row copy button and the swipe-right copy are gone, because "why do Chaavi items need a copy button? Chaavi is simple for now: it should just pull up a popover that shows the password details"; copying the password or code stays reachable through the sheet and the hold menu | Features/Chaavi/SmartCopyMenu.swift; ItemMenu.swift; Types/ChaaviCopyField.swift; ChaaviStore.swift (value) | Chaavi POST /v1/items/:id/reveal, /totp | toast |
| Favorite and delete | Star or unstar from the hold menu; delete after confirmation (swipe left or the hold menu) | Features/Chaavi/ChaaviList.swift; ChaaviStore.swift | Chaavi PATCH /v1/items/:id, DELETE /v1/items/:id | store.error |
| New item | Login (generated password with length and symbols, or typed; website, username, one-time-code key) or secure note; folder, star, notes | Features/Chaavi/NewItemSheet.swift | Chaavi POST /v1/items, POST /v1/generate | refusal shown in sheet |
| Type icons | Every item shows its Chaavi type (login, note, card, identity, sshKey, bankAccount, driversLicense, passport) as one SF Symbol from one table, in a fixed half-side frame on a sage tile; the kind filter, search suggestions, detail and new item use the same table. Branded site icons were dropped at Ankur's request (they did not appear and are not wanted) | Components/Chaavi/ChaaviTypeIcon.swift; Types/Chaavi.swift (kindName) | - | unknown type draws a dashed square |
| Landscape | The same list with the open item's detail docked on the trailing side instead of a sheet, its row selected; secrets still ask for Face ID | Features/Chaavi/ChaaviPage.swift | Chaavi GET /v1/items, /v1/folders | as Browse and Item detail |
| Live | Vault reloads when Chaavi announces a change | Stores/ChaaviStore.swift | Chaavi SSE /v1/events | - |

### Ghar

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Overview | Each light is a glass pebble in its real colour with its brightness as the ring, its name and one short line under it; tap switches it (an unreachable or non-switching one opens its sheet), hold lifts it into the system context menu (Light settings, Turn on or off, Brightness 100/75/50/25, Tags). All off and Evening are two glass buttons at the top. The chosen scope (Everywhere or a tag) has a header with its on count, a glass power button and a brightness slider that sets every light shown; a tag's name opens the tag page, and a tag's grid ends with an Add pebble. The page reads Ghar again on every change | Features/Ghar/GharPage.swift; GharPebbles.swift; LightPebble.swift; GharScopeHeader.swift; LevelBar.swift; GharLayout.swift; Components/Controls/GlassPebble.swift | Ghar GET /devices, SSE /changes, POST /devices/:id/command | placeholder pebbles; No devices yet; Ghar is not answering with Try again (GharPhase.swift); error line over devices already shown; unreachable pebble dashed |
| Light sheet | On or off, a glass brightness slab, warmth and color sliders, preset swatches, tags menu (New tag), rename | Features/Ghar/LightSheet.swift; BrightnessSlab.swift | Ghar POST /devices/:id/command, PATCH /devices/:id | command put back with a toast on refusal |
| Tags (no rooms) | Devices carry any number of tags and show under each; the tag page has a glass brightness slab with a power button, its lights as pebbles, one glass menu for the other tags among them (switches those lights, New tag), and a bar menu to rename, add lights or delete (devices stay; delete keeps its one confirmation because a tag's membership is tedious to rebuild). There is no room concept | Features/Ghar/TagPage.swift; BrightnessSlab.swift; GharStore.swift | Ghar POST /tags, /tags/:id/devices, PATCH /tags/:id, DELETE /tags/:id | toast per failed change |
| Scenes | All off and Evening (every light at one brightness in warm white): two glass buttons on the page, and in the bar's menu | Stores/GharStore.swift; GharScopeHeader.swift (GharScenes); GharMenu.swift | Ghar POST /devices/:id/command | toast |
| Landscape | A switchboard on one row: the scope's header with its power button, the brightness slider and the two scenes, then the pebbles as wide as the room allows. The bar's glass menu chooses the scope as in portrait (the chip row is gone). The light's inspector docks on the trailing edge instead of a sheet, its pebble marked, and the row folds to header and scenes (symbols only) over the slider | Features/Ghar/GharLandscape.swift; GharPage.swift | Ghar GET /devices, SSE /changes, POST /devices/:id/command | as Overview and Light sheet |
| Ghar menu | One glass button in the bar that chooses what Ghar shows: All off, Evening, then Everywhere and every tag with what is on, the shown one checked, and New tag; it names the tag while one is chosen. The chosen scope is remembered between launches | Features/Ghar/GharMenu.swift; Components/Controls/GlassMenu.swift; App/PhoneHome.swift (ghar.scope) | Ghar | - |

### System

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Overview | The page is one inset grouped list, as Settings: health and uptime, then system capacity gauges for processor, memory and disk (amber past 65 percent, red past 85) | Features/System/SystemPage.swift; SystemOverview.swift | Nas GET /status (every 2 s while open) | placeholder rows; stale banner; module banner; error state |
| Services | One row per module with its health; hold: Show its errors or Copy status | Features/System/SystemPage.swift; ServiceRow.swift | Nas GET /status | same |
| Drives | Model, free space, used bar (red over 85 percent), mount | Features/System/SystemPage.swift | Nas GET /status | same |
| Tasks | Browser and terminal helper tasks not asleep, with owner; tap opens the task sheet | Features/System/SystemPage.swift; Components/Tasks/TaskRow.swift | Nas GET /tasks, SSE /events | hidden when empty |
| Devices on dadi | Every device but the box, online first; hold: Copy address or name. Read-only | Features/System/SystemPage.swift; SystemStore.swift | Nas GET /clients (every 2 s) | hidden when empty |
| Recent errors | Latest error log lines grouped; narrow to a module; tap for the raw JSON line; hold copies the line | Features/System/SystemPage.swift; SystemStore.swift | Nas GET /logs?level=error (every 10 s) | error state |
| Landscape | The same list turned; the bar's menu still jumps to a section | Features/System/SystemPage.swift | Nas GET /status, /tasks, /clients, /logs | as Overview |
| System jump menu | The bar's menu, headed by the box's health and uptime: each section with what it holds, scrolling the page to it | Features/System/SystemMenu.swift | - | - |

### Toasts, haptics, notifications

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Toasts | Glass banners at the top of the page, 5 s hold, same key replaces, tap runs its action: routed, router failed, router send failed, wake failed, side problem (Agents may be out of date) | Components/Toast/Toasts.swift; App/PhoneHome.swift | - | - |
| Ghar toasts | Ghar keeps its own Toaster for failed changes | Stores/GharStore.swift:17 | - | - |
| Haptics | 39 sensoryFeedback sites: selection on tabs, filters and view switch; success on routed send; light impact on send and receive; warning on Stop; tick and undo | grep sensoryFeedback in Features and Shared | - | - |
| Notifications | None. No UNUserNotificationCenter, no push registration, no background fetch; Hath news reaches the phone only while the app is open | - | - | - |

### Apple Watch app

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Talk to Dadi | Tap the mark, dictate or scribble; words go to the router through the phone; status idle, routing, Sent to NAME, or the failure | DadiWatch/DadiPage.swift; WatchStore.swift | WatchConnectivity then Hath POST /router | idle; routing; sent; failed (tap clears) |
| Today | Plan on now with progress, up next with countdown, rest of day (declined muted), checklist where a tap ticks or takes the tick back; Past due flag | DadiWatch/TodayPage.swift | WatchConnectivity then Yaad plans, tasks, PUT /planner/tasks/done | Open dadi on your iPhone; Nothing planned; No tasks today; tick put back with reason |
| Agents | Latest threads with each agent's tile (its chosen icon), unread, state and Hath's activity line; open one for the latest message and a dictated reply | DadiWatch/AgentsPage.swift | WatchConnectivity then Hath GET /threads, /agents, POST /messages | Open dadi on your iPhone; reply Sent or error |
| Box | Healthy or which modules are down, updated time, iPhone not nearby | DadiWatch/BoxPage.swift | WatchConnectivity (snapshot from Hath/Nas) | placeholder; iPhone not nearby; problem text |
| Phone relay | Phone answers watch requests, pushes a snapshot as application context when something changed or the app comes forward, restarts the node if the watch woke it | Features/Watch/WatchRelay.swift; Core/Watch/WatchLink.swift | Hath, Yaad | request timeout error to the watch |
| Not on the watch | No complications, no widgets, no notifications, no haptics of its own, no direct network, no markdown rendering (math read as Unicode) | DadiWatch/ | - | - |

### Widgets, Live Activities, App Intents, Shortcuts

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| None | No WidgetKit, ActivityKit, App Intents, App Shortcuts, Share extension, URL scheme or onOpenURL handling in any target (grep verified) | app/project.yml targets: Dadi, DadiWatch, DadiTests, DadiUITests | - | - |

### Theming and motion

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Light and dark | Colour tokens are asset-catalog colour sets with dark variants; no in-app override | Assets.xcassets (Bone, Ink, Sage, Tide, Late, Slab families); Design/Motion.swift | - | - |
| Tokens and type | Named colours (bone, ink, sage, tide, late, danger, slab), Noto Sans Gujarati for the wordmark with ink-centring; a 4 pt Spacing scale (x1 to x8) and Radius for every gap and corner | Design/Font+Dadi.swift; Design/Spacing.swift; Design/Radius.swift; Fonts/NotoSansGujarati.ttf | - | - |
| Motion | Motion.settle (0.55 s), snap (0.32 s), pop, breath; FieldBloom, Thaali's nine drifting pools, behind every page | Design/Motion.swift; Design/FieldBloom.swift; Design/Reveal.swift | - | - |
| Reduce Motion | Read only in Design/Motion.swift (`@ReducedMotion`, `.dadiAnimation`, `.ambient`); skeleton, FieldBloom, reveal and router mark hold still; an architecture rule keeps it there | Design/Motion.swift | - | - |
| Dynamic Type | Every font is a text style (`.system(size:)` lives only in Design); frame-bound text uses Font.fitted; dense surfaces clamp at accessibility2; TitleFit measures at the reader's size | Design/Font+Dadi.swift; Features/Planner/TitleFit.swift | - | - |
| Reduce Transparency | Handled by the system bars, menus, sheets and glass | - | - | - |

### Accessibility

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Labels and hints | 72 accessibilityLabel sites; unread badge reads N unread; activity pill updatesFrequently | grep accessibilityLabel | - | - |
| Touch targets | Icon buttons are 44 pt or padded to it | Features/ (frame(minHeight: 44)) | - | - |
| Identifiers | Only 3 accessibilityIdentifiers (agent-card, connecting-wordmark, connecting-forget) for UI tests | grep accessibilityIdentifier | - | - |

### Dev and test harness

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Harness | Swift Testing suite that mounts 90-odd scenes (landscape ones turn the simulator to landscape, 956 by 440 pt on the Pro Max) (pages, sheets, states) over a stubbed *.dadi URLProtocol with typed fixtures, or over a recorded snapshot of the real services that refuses every write, and photographs each to a PNG (`khisso-tools/shots.sh`, which sets `KHISSO_SHOTS`); `smokeScenesRender` mounts the scenes that need no data on every DadiTests run, CI included. `KHISSO_BOARD_FIXTURES` points at the design boards' fixtures.json when it is not in the workspace | DadiTests/Harness/PreviewHarness.swift; DadiTests/Harness/Scenes.swift; DadiTests/Harness/Hosts.swift; DadiTests/Harness/StubProtocol.swift; DadiTests/Harness/Fixtures.swift | stubbed Hath, Yaad, Nas, Ghar, Chaavi | scenarios: normal, asking, flaky, dead; HATH state list |
| Architecture rules | One suite that reads the sources: documentation, layers, naming, Spacing, fonts, Reduce Motion, clients only behind stores, no networking in views, view files under 300 lines; each rule's allowlist only shrinks and ends with the entries justified in the file | DadiTests/Architecture/ArchitectureTests.swift; DadiTests/Architecture/ArchitectureAllowlist.swift | - | - |
| Parity | Every source path the Capabilities tables cite exists, and every file under Components is named in the Shared UI ecosystem table | DadiTests/ReadmeParityTests.swift | - | - |
| Unit suites | 260 tests over setup codes, errors, events, planner layout, task logic, timeline items, folders, Chaavi items, Nas status, agent facts, wakes, routines, links, math, replies, pinned tasks, files and camera drafts | DadiTests/*.swift | - | - |
| UI tours | Read-only tours of the installed app on live data (`sim-live.sh`): ScreenshotTour (the live walk, landscape, the Agents surface and its composer, and the Connecting screen with -holdConnecting) and NativeTour (every navigation bar, filter and jump menu, search, a thread, the agent sheet and the system context menu, in light, dark and landscape); a shot per screen | DadiUITests/ScreenshotTour.swift; DadiUITests/NativeTour.swift | live | - |
| khisso-tools | check.sh, check-ios.sh, tests.sh, tests-unit.sh, tests-device.sh, shots.sh, shots-ui.sh, deploy.sh, lib.sh (one heavy job at a time); tests-sim.sh, sim-shots.sh and sim-live.sh run on the iOS simulator | planner-ui-2026-11-15/khisso-tools/ | - | - |
| CI | go vet and test, xcframework, DadiTunnel compile, DadiTests in the Simulator (unit suites, the Architecture rules and the harness smoke scenes), unsigned device build with the watch app; DadiUITests and the full scene shoot do not run in CI | .github/workflows/ci.yml | - | - |

### Phone bench (one-off checks on the real phone)

`planner-ui-2026-11-15/khisso-tools/bench.sh build` builds the app and the UI tests for the tethered iPhone once (and after each code change); `bench.sh <script> <outdir>` runs a script through `DadiUITests/Bench.testScript` without rebuilding (about 25 to 40 s with a launch) and exports each `shot` as `<outdir>/<name>.png`. The script reaches the test as `TEST_RUNNER_BENCH_SCRIPT`; one command per line (or `;`), `#` comments:

- `launch [args…]`: (re)launch the app with launch arguments
- `tab <label>`: tap a tab bar item
- `tap <identifier or label>`, `hold <identifier or label> [seconds]`
- `swipe up|down|left|right [element]`, `pinch <element> [scale]`, `scrollto <element>`
- `type <text>`: into the field that has the keyboard
- `wait <element> [seconds]`, `exists <element>`, `absent <element>`
- `back`: the navigation bar's back button; `sleep <seconds>`; `shot <name>`

It is read-only by default: a tap or hold on a switch, a slider, a light or a label naming a write (send, delete, stop, pause, mark read, all off, evening, save, lock now…) is refused; `allowWrite <command>` lifts that only when `BENCH_ALLOW_WRITE=1` is set with Ankur's approval. The phone talks to the real box (there is no read-only transport on a device), and opening a thread marks it read. Full-device captures: `xcrun devicectl device capture screenshot --device <udid> --destination <file>`.

## Not supported (by design or yet)

- Takeover of an agent's browser or terminal: not supported (watch only; no input path). Pause, Resume, Stop task and messaging the agent are the controls (Components/Tasks/TaskSheet.swift).
- Pause or Resume an agent: only Stop exists; Pause and Resume are for helper tasks (Features/Agent/AgentSheet.swift).
- Create, edit, delete or reschedule plans and tasks: Planner is read-only except tick and attended (Features/Planner/PlannerActions.swift).
- Edit a Chaavi item: create, favorite and delete only (Core/API/ChaaviClient.swift has no update).
- Forget this device while online: Forget exists only on the Connecting screen (Features/Join/ConnectingView.swift); there is no settings page.
- Push or local notifications, widgets, Live Activities, App Intents, Shortcuts, Share extension, URL scheme, watch complications: none.
- Offline reads: no on-disk cache; a relaunch offline shows Connecting, and only an already-loaded session shows stale data.
- iPad and Mac: iPhone only (TARGETED_DEVICE_FAMILY 1, Mac designed-for-iPhone off).
- Message history paging and in-thread search: GET /messages is read whole, no limit (Features/Thread/ThreadView.swift load).
- Ghar rooms: tags only; no scenes beyond All off and Evening; no automation editing. Ghar pebbles have no drag-to-set-brightness (the scope slider and the sheet slab set it).
- A file browser over Nas: box:// links, Inbox uploads, the viewer and Link from box only; no rename, move, new folder or trash (thaali's explorer has them).
- Attachments: Hath dropped them (thaali edc8f34); a file in a message is a box:// link and nothing else.
- Forcing dark or light in the app: it follows the system.

## Shared UI ecosystem

Every file under `app/Dadi/Components` and `app/Dadi/Design`, by role folder; `ReadmeParityTests` fails when a component file is missing here or a path in Capabilities does not exist.

| File | What it is for | Used by |
| --- | --- | --- |
| Components/Agent/AgentIconCatalogue.swift | the one table from Hath's 73 icon keys to SF Symbols, checked against the catalogue by PresenceTests | AgentTile |
| Components/Agent/AgentTile.swift | an agent's avatar: one glass orb for every agent (system Liquid Glass with Thaali's body gradient, specular, caustic and rims, 36 percent corners), only the chosen icon varies, in a fixed frame half the side; interactive where it is the control | Agents grid and list, thread header, agent sheet, Planner keepers, watch Agents |
| Components/Chaavi/ChaaviTypeIcon.swift | ChaaviTypeIcon, the one table from Chaavi item type to SF Symbol, and ChaaviTypeTile, its fixed-frame sage tile | Chaavi rows, detail, filter, tab |
| Components/Agent/WorkingMark.swift | the working mark on a tile: the three flowing dots (ProcessingMark) in a small glass capsule on its shoulder, the only motion whether the agent thinks or runs a tool | Agents grid |
| Components/Controls/PresenceGridLayout.swift | the Now grid's Layout: columns and tile size by count, last row centred, tiles glide on change | Agents grid |
| Components/Brand/DadiMark.swift | the Talk to Dadi mark (the da in a ring; the arc turns while routing) | dock bar, landscape bar button, thread bar |
| Components/Agent/ActivityChip.swift | ActivityChip, the status above the composer | Thread |
| Components/Agent/Agent.swift | one-line message previews and agent naming | Agents list, Thread quote card, watch |
| Components/Agent/ProcessingMark.swift | ProcessingMark, the three flowing dots | Agents, Thread, watch |
| Components/Popover/PopoverCard.swift; PopoverFact.swift; PopoverHeader.swift; View+Popover.swift | the popover language: near-white cards (thin material, rule hairline) with a title and count, Thaali's label/value facts, the glyph tile and full title centred in line, and `popoverPresentation()` (medium and large detents, grabber, the field held still, no Done) | agent sheet, routine and reminder popover, helper task popover |
| Components/Format/RelativeAge.swift | the one wording of relative ages and spans, compact with no space (now, 45s, 12m, 1h 5m, 5h, 9d, 8w, 3mo, 2y; "5h ago", "in 12m"), `spoken` and `.spokenAges` so VoiceOver hears the long form | agent sheet facts, wakes and routines, helper task rows and card, System errors and log detail, the stale banner, Planner situations and tasks |
| Components/Agent/WakeFormat.swift | how wakes, outcomes and tool results are worded | Agent sheet, task sheet |
| Components/Controls/Breadcrumb.swift | Breadcrumb and BreadcrumbStep: a box:// folder's path from Home, the middle folded into an ellipsis menu when narrow, `Breadcrumb.collapse` (kept: QuickLook has no folder path) | file viewer folder listing |
| Components/Controls/CheckCircle.swift | the round checkbox as Reminders draws it: circle to checkmark.circle.fill with the symbol replace | Checklist, Someday |
| Components/Controls/GlassPebble.swift | a round glass control holding a symbol, tinted by what it stands for, with a ring (brightness progress, or dashed when out of reach); custom because Apple has no round tinted control with a progress ring | Ghar light pebbles |
| Components/Controls/PebbleRing.swift | what circles a GlassPebble: none, a progress arc over a faint track, or a dashed ring | Ghar |
| Components/Controls/GlassMenu.swift | one glass button that opens a system Menu in place of a chip row; prominent and named while its choice narrows the page | pages with a filter or scope |
| Components/Controls/LiftCellStyle.swift | the press of a Now tile or an Agents row: draws nothing, so the context menu lifts the live cell with the system's own dip, platter and shadow (research: press-and-hold-research.md) | Agents |
| Components/Controls/Hairline.swift | the one hairline divider | every list |
| Components/Controls/TabReselect.swift | tab re-tap detection and reset rules | Home |
| Components/Files/BoxLink.swift | box:// parsing and building | Thread, Inbox, FileViewer, watch |
| Components/Files/FileLink.swift | FileLink, BoxFiles, BoxLinkCopies, the boxLinks modifier, the Markdown box link renderer | Thread, agent sheet, file viewer |
| Components/Files/FileSymbol.swift | the SF Symbol for a file or folder by type | FileLink, file viewer |
| Components/Files/FileViewer.swift | the viewer sheet with QuickLook, folder lists and pick mode | Thread, agent sheet, composers |
| Components/Layout/LandscapeLayout.swift | LandscapeLayout and `\.landscape`: the one test of landscape (compact height) every page reads | shell, every landscape page |
| Components/Layout/Pane.swift | a titled panel on the raised surface, filling the room it is given | Ghar, Chaavi, System landscape |
| Components/Layout/SplitPane.swift | two panes with a hairline between, the leading one a share of the width | Planner, Ghar, Chaavi landscape |
| Components/Markdown/AgentMarkdown.swift | markdown renderer and InlineMarkdown for user bubbles | Thread, wakes, routines, charter |
| Components/Markdown/LinkFormat.swift | how links are worded | AgentMarkdown, watch |
| Components/Markdown/MathDelimiters.swift | thaali's single-dollar math rule | AgentMarkdown, UnicodeMath, watch |
| Components/Markdown/UnicodeMath.swift | LaTeX to Unicode for previews | Agent previews, watch |
| Components/Markdown/View+ChatLinks.swift | link styling for markdown | AgentMarkdown |
| Components/Sheets/ActionRail.swift | ActionRail and RailItem: a sheet's actions as list rows (destructive in red); a yes/no question as two bordered buttons | plan, task, Ghar, Chaavi sheets |
| Components/Sheets/DetailSheet.swift | the one sheet anatomy, as Apple's detail sheets: a navigation bar with the title and Done over an inset grouped list (situation and accessory, facts, actions, problem, sections, a full-width live screen); SheetLayout | plan, task, light, Chaavi item, System log |
| Components/Sheets/FactRow.swift | FactRow (a LabeledContent row, or label over a wrapped value) and InsetCard (a titled list section) | all sheets and System |
| Components/Sheets/SituationLine.swift | SituationLine and SituationTone: the one status line at the top of a sheet | all sheets |
| Components/States/ErrorCard.swift | a failed first read as a system ContentUnavailableView: the service and its status, the reason, Try again | Planner, System, Connecting |
| Components/States/LoadPhase.swift | LoadPhase and PhasePlaceholder: placeholder rows while loading, ContentUnavailableView when empty | Ghar, Chaavi |
| Components/States/ReconnectIndicator.swift | `.reconnecting(_:retry:)`: the quiet reconnecting state over Home, dimmed slightly: a pulsing mark, then a line with Retry, then the failure card | Home (DadiApp) |
| Components/States/ProblemLabel.swift | the one inline error label | every page and sheet |
| Components/States/SkeletonRows.swift | loading rows in the system placeholder fill | sheets, System |
| Components/States/StaleBanner.swift | StaleBanner and ModuleBanner | Planner, System |
| Components/Surfaces/Expandable.swift | a DisclosureGroup labelled with a title, a secondary line and a trailing value, for disclosures inside lists (the agent sheet has its own SheetDisclosure) | Someday, Checklist done |
| Components/Surfaces/SkeletonBar.swift | one loading bar in the system placeholder fill | Planner skeletons |
| Components/Surfaces/View+Frosted.swift | frostedBacking behind glass | Home, Thread, dock |
| Components/Surfaces/View+PinnedTitle.swift | `pinnedLeadingTitle(_:)`: a small bold title pinned at the top left beside the bar's buttons, never large, with no bar background band and a soft top scroll edge | Agents (other pages when Ankur says) |
| Components/Tasks/BrowserView.swift | the live H.264 browser picture | task sheet, thread pin |
| Components/Tasks/BrowserWindow.swift | a browser in a window frame with its address | task sheet, thread pin |
| Components/Tasks/H264.swift | H.264 NAL splitting for the browser stream | BrowserView |
| Components/Tasks/PinnedTasks.swift | the newest live browser and terminal of an agent | thread pin |
| Components/Tasks/TaskRow.swift | a helper task row, and TaskTerminal | agent sheet, System, thread pin |
| Components/Tasks/TaskSheet.swift | the helper task card: pause, resume, stop | agent sheet, System, thread pin |
| Components/Thread/AddMenu.swift | the plus menu, a system `Menu` that leaves the keyboard up | Composer |
| Components/Thread/AddPickers.swift | the photo, document and box pickers both composers share | Composer, Thread |
| Components/Thread/CameraModel.swift | the capture session behind the viewfinder | CameraPanel |
| Components/Thread/CameraPanel.swift | the in-place viewfinder | Composer |
| Components/Thread/CaptureBatch.swift | single or several photo mode | CameraPanel |
| Components/Thread/ComposerHost.swift | how a composer comes out of the dock bar and goes back: mounted always, riding the keyboard by layout, shown while open, flying from and back to the bar's measured frame on one spring | router composer, thread composer |
| Components/Thread/DockStage.swift | the dock bar's measured frame and whether a composer is out of it | dock accessory, ComposerHost |
| Components/Thread/Composer.swift | the one floating composer: a split glass plus, the field capsule and the send circle; `.router` adds the dadi mark and the in-place viewfinder, `.thread` hands sources to the thread | router composer, thread composer |
| Components/Thread/DraftFile.swift | a staged file with its upload state | Composer, Thread |
| Components/Thread/FileStrip.swift | staged photos and files as removable tiles | Composer, Thread |
| Components/Thread/Inbox.swift | the upload of staged files to the month's Inbox and the message that links them | Composer, thread draft, router dock |
| Components/Thread/HeldPhotos.swift | what was taken in several-photo mode, with Done | CameraPanel |
| Components/Thread/Viewfinder.swift | the camera preview layer | CameraPanel |
| Components/Toast/Toasts.swift | Toast, Toaster, ToastStack: glass banners over the top of the page, as system banners drop in (iOS has no in-app toast with an action); one Toaster for the app, shown by the newest surface that calls `.toasts`; a toast may carry one action such as Retry or Undo | Home, Ghar sheets |
| Design/Glass+Dadi.swift | the glass treatment coloured by what a thing stands for (`dadiHued`: tint at a strength, interactive) | light pebbles |
| Design/FieldBloom.swift | the ground under every page (Thaali 78e7db5): flat bone or the dark base with nine faint sage, cool and warm pools drifting out of step, transforms only at 20 fps, still under Reduce Motion; `fieldGround()` puts it behind a navigation page | every tab's page and the thread; Join, Connecting |
| Design/Font+Dadi.swift | the type scale as text styles, Font.fitted, wordmark and ink centring | all pages |
| Design/Motion.swift | Motion, ReducedMotion, dadiAnimation and ambient | all pages |
| Design/Radius.swift | the even corner radii | all pages |
| Design/Reveal.swift | Arrive and the reveal transition | WakeRow |
| Design/SensoryFeedback+Haptics.swift | haptics by meaning: pick, done, caution, fail, press, touch, arrive | all pages |
| Design/Spacing.swift | the 4 pt spacing scale, Spacing.x1 to x8 | all pages |

One owner per concern: state views in States, every sheet through DetailSheet with the system detents, every composer through Composer, every toast through the one Toaster, every network call through a store, every gap through Spacing and every font through a text style.

## Config vs env

There is no environment configuration.

- **Extension:** the app writes `control_url`, `hostname`, `app_group` and `keychain_group` into the VPN configuration's `providerConfiguration`; the auth key lives in the shared Keychain (service `com.dadi.tunnel`, account `auth_key`); node state is `tailscale/` in the app-group container. A missing value fails the tunnel start with its name.
- **In-app node:** `dadi_app_start` takes the same `node.Config` JSON (`control_url`, `hostname`, `auth_key`, `state_dir`) and returns the proxy port. The app points its HTTP client's CONNECT proxy at `127.0.0.1:<port>`; the proxy refuses any target that is not `*.dadi` or a `100.64.0.0/10` address.

The auth key is used only for the first login. A saved node restarts with its own key, so an expired setup code never breaks a restart.

## Local run

The app (iPhone and the watch it carries) joins dadi with the in-app node, so it needs no paid Apple account: a free Personal Team signs it. Setup codes carry the control URL `https://<relay hostname>`, so a device joins from any network.

```sh
./scripts/build-xcframework.sh                      # build/Dadi.xcframework, linked by the app
cp app/Signing.xcconfig.example app/Signing.xcconfig # set DEVELOPMENT_TEAM (gitignored)
(cd app && xcodegen generate && open Khisso.xcodeproj)
xcodebuild -project app/Khisso.xcodeproj -scheme Dadi -destination 'platform=iOS Simulator,name=iPhone 18 Pro' test
```

Without a simulator runtime, run unit tests and screenshots on the tethered iPhone with `planner-ui-2026-11-15/khisso-tools/` (`tests-unit.sh`, `shots.sh`, `shots-ui.sh`, `deploy.sh`); one heavy job at a time.

```sh
go test ./...
./scripts/build-xcframework.sh          # build/Dadi.xcframework
(cd apple && xcodebuild -scheme DadiTunnel -destination 'generic/platform=iOS' build)   # DadiTunnel against the local xcframework
```

## CI / CD

| Workflow | When | What |
| --- | --- | --- |
| `ci.yml` → `ci` | PR + push to `main` | `go vet` and `go test`; build `Dadi.xcframework`; compile DadiTunnel; test the app (`DadiTests` only) in the iOS Simulator and build it, with the watch app, for iOS, unsigned |
| `ci.yml` → `publish` | `main` after `ci` | GitHub Release `khisso-network-<sha>` with the xcframework and its checksum |

## Logging / error codes

Every log line is JSON with `time`, `level`, `service` (`dadi`) and `msg`. The extension hands lines to the provider, which writes them to `os.Logger` under the extension's bundle ID; the app logs to `os.Logger` under `com.dadi.khisso`. Service errors reach the app as `{error: {type, message}}` and are shown with their message.
