# Khisso

Khisso is dadi's app for iPhone and Apple Watch (shown as dadi; khisso is the internal name), and the network layer that joins the phone to dadi. It is the phone's own product: the device that is always on you, and what the watch and later wearables tether to. The Mac, Windows and Linux use thaali. See the Khisso and dadi Tunnel specs.

The network layer runs dadi's Tailscale node against the box's Headscale, so the app never touches networking itself. On iOS it is the engine inside the dadi packet-tunnel extension (the OS lists it as a VPN named dadi) or, for builds signed without the Network Extension entitlement, an in-app node that only the app's own traffic uses. The watch has no node: the iPhone app relays for it. Desktops are thaali's, which runs the stock `tailscaled` itself.

## Dependencies

- Headscale on the box (the control server in each setup code).
- Tailscale `v1.82.0` (`tailscale.com`), used as a library: `ipn/ipnlocal`, `wgengine`, `ipn/store`, `wgengine/router`, and `tsnet` for the in-app node.
- MarkdownView `3.0.0` (`github.com/LiYanan2004/MarkdownView`, MIT, on swift-markdown with Highlightr and SwiftMath) renders agent messages on the iPhone: CommonMark and GitHub tables, task lists, strikethrough and autolinks, LaTeX math (`\(…\)`, `$$…$$`, `\[…\]`, and `$…$` only when it reads as LaTeX, by thaali's rule, so prices stay prices), highlighted code, links, images and SVG, matching thaali's Streamdown. The watch does not link it (it cannot typeset math there); its previews, and the drawer's, read math as Unicode.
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
    Dadi/Types/       Hath, Yaad timeline, Ghar, Chaavi and Nas contracts
    Dadi/Shared/      API clients, Connection (setup code, in-app node), design, components (including `box://` links and the file viewer), the watch link
    Dadi/Features/    Join, Home (shell, dock, drawer), Dadi (Chats, router dock), Thread, Camera (attach and viewfinder), Agent (sheet, wakes, helper tasks, H.264 live browser), Planner, Ghar, Chaavi, System, Watch (the relay)
    DadiWatch/        the watch app: Talk to Dadi, Today, Agents, Box (no complications)
    DadiTests/        unit suites (291 tests) and PreviewHarness, the screenshot scenes
    DadiUITests/      ScreenshotTour, a read-only UI tour for a device
  scripts/            build-xcframework.sh
```

## Capabilities

Derived from the current code under `app/` (read-only audit, 2026-11-28); paths are relative to `app/Dadi/` unless they start with `DadiWatch/`, `DadiTests/`, `DadiUITests/` or a repo path. The flat form is `planner-ui-2026-11-15/capabilities-khisso.md`. Rows were read in source, not run.

### Shell, tab bar, drawers, routing, orientation

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Five-tab dock | Switch Chats, Planner, Ghar, Chaavi, System in the system tab bar (liquid glass); it minimises on scroll; the Chats tab badge is the sum of unread replies | Features/Home/PhoneHome.swift (dock, chatsBadge) | Hath GET /threads (unread) | - |
| Tab re-select | Re-tap the open tab: a sub-state returns to its root (Chats list, Chaavi everything, Ghar everywhere, System overview, Planner Timeline/Day/today), a root scrolls to top or to now | Shared/Components/TabReselect.swift; PhoneHome.reselected | - | - |
| Side drawer | Swipe from the 36 pt left strip, flick, or tap the menu button; each tab has its own drawer; tap or swipe left closes; opening dismisses the keyboard; disabled while a thread is open | Features/Home/PhoneHome.swift (Drawer, drawerDrag) | - | - |
| Page name bubble | Glass bubble with the page name; on a thread it opens the agent sheet; the Planner shows its period label, the Checklist its name | Features/Home/PhoneHome.swift (NameBubble, topBar) | - | - |
| Orientation | Portrait on every tab; landscape only on the Planner, which then shows Week full screen with no dock; a screen left in landscape elsewhere is turned back | Shared/AppOrientation.swift; PhoneHome.wide | - | - |
| Chats stack | Thread pushes on the Chats list, edge-swipe pops; the open thread is kept while another tab is open | Features/Dadi/ChatsRoute.swift; PhoneHome.dadiContent | - | - |
| Offline shell | After being online, Home stays on screen at half saturation under an Offline pill that says when dadi last answered; the dock bar dims and cannot open | DadiApp.swift; Shared/Components/States.swift (OfflinePill); Dadi/RouterDock.swift | Hath GET /health (poll, 10 s online / 1 s connecting) | offline pill; no cached data across launches |
| Hath event stream | Threads, unread, agent state, live counts and router runs follow Hath live; stream reopens on foreground with 1 s to 30 s backoff and reloads on each connect | Features/Home/HomeView.swift (HomeStore.follow/apply) | Hath SSE GET /events: message, thread_read, wake_started, wake_activity, wake_ended, schedules_changed, router_started/finished/failed | liveError string; toast on side problem |
| Service change streams | Planner, Chaavi, Ghar and System reload when their service announces a write; counters also bump on every reconnect | Shared/API/LiveData.swift; Shared/API/{Yaad,Chaavi,Ghar,Nas}Client.swift | Yaad /events, Chaavi /v1/events, Ghar /changes, Nas /events (SSE) | problem string per source |

### Onboarding, join, connecting, forget, reconnect

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Scan setup code | Point the camera at the QR from dadi devices add NAME --qr; accepted code celebrates then joins; flashlight button for dim screens | Features/Join/JoinView.swift; Join/QRScanner.swift | setup code (base64 JSON: control URL, preauth key, device name); in-app node | camera permission asked once; invalid code shows reason |
| Paste setup code | Paste the code from the clipboard when there is no camera or scanning is declined; Scan the code instead switches back | Features/Join/JoinView.swift | same | empty / unreadable / missing-field messages (SetupCode.Failure) |
| Setup code storage | Code is saved in the data-protection Keychain, this device only; a pasted code replaces the node state so the key registers a fresh device | Shared/Connection/SetupCode.swift; Connection.join | Keychain | Keychain error surfaced |
| Connecting screen | Breathing wordmark while the node logs in and Hath answers; the shared error card says why dadi cannot be reached, with Try again | Features/Join/ConnectingView.swift | Hath GET /health through the in-app node (CONNECT proxy to *.dadi) | connecting; error card with node detail |
| Forget this device | After a delay of still connecting, Forget this device appears and confirms; it stops the node and deletes the code and node state. Reachable only from the Connecting screen | Features/Join/ConnectingView.swift; Connection.forget | local only | confirmation dialog |
| Automatic reconnect | Node restarts when it failed to start or Hath has been quiet a minute; a foreground return checks at once and restarts a suspended node on the first miss; online forgives missed checks | Shared/Connection/Connection.swift (watch, refresh, check) | Hath GET /health | connecting / failed(message) / online states |
| In-app node | Tailscale node inside the app (no Network Extension entitlement needed); only *.dadi and 100.64.0.0/10 are proxied | Shared/Connection/InAppNode.swift; internal/inapp | Headscale via control URL | failed(message) retried |

### Home (the phone's home surfaces)

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Home shell | Home is the five-page dock plus drawer; there is no widget grid or dashboard page. Every page runs full height under the floating menu button and name bubble | Features/Home/PhoneHome.swift; Home/HomeView.swift | - | - |
| Chats entry | Chats tab: conversations by day of last message, search, per-agent state dot, unread badge (see Chat) | Features/Dadi/ChatsView.swift | Hath GET /threads, GET /agents | skeleton rows; No chats yet; Try again on error; no-match line |
| Planner entry | Planner tab (see Planner) | Features/Planner/PlannerPage.swift | Yaad | loading skeleton; empty; stale banner offline; error card |
| Ghar entry | Ghar tab (see Ghar) | Features/Ghar/GharPage.swift | Ghar | skeleton; No devices yet; error label |
| Chaavi entry | Chaavi tab (see Chaavi) | Features/Chaavi/ChaaviPage.swift | Chaavi | skeleton; empty; error label |
| System entry | System tab (see System); Hath is shown there only as a service, there is no separate Hath page | Features/System/SystemPage.swift | Nas | skeleton; stale banner; error card |
| Talk to Dadi dock bar | Glass capsule above the tab bar on every page but a thread; tap opens the router composer; the mark turns while any router run is active, on any device | Features/Dadi/RouterDock.swift (RouterDockBar, RouterMark); Thread/DockAccessory.swift | Hath POST /router; GET /router (runs in flight) | dim and disabled offline; Available when Dadi has finished routing |
| Planner widget (not mounted) | PlannerWidget tile and WidgetLogic exist but PlannerWidget is only instantiated by the screenshot harness; WidgetLogic.tilePlans feeds the watch snapshot | Features/Planner/PlannerWidget.swift; DadiTests/PreviewHarness.swift:727; Watch/WatchRelay.swift:100 | Yaad POST /planner/plans, /planner/tasks | dead in the shipped app |

### Planner

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Day | Hour grid for one day (56 pt/h) with a week strip, all-day band, Now line and a Now button, free-time gaps; swipe the empty day to move a day; pull to refresh; opens at 45 min before now | Features/Planner/DayView.swift; WeekStrip.swift; AllDayBand.swift; NowLine.swift | Yaad POST /planner/plans, POST /planner/tasks | loading skeleton; empty; stale banner offline; error card |
| Week (landscape only) | Seven day columns from Monday on a shared scroll with pinned day headings, all-day text, +N more, arrows to neighbouring weeks; the Planner shows it whenever the phone is landscape | Features/Planner/WeekView.swift; WeekLayout.swift; PlannerPage.swift | Yaad POST /planner/plans, tasks | loading skeleton; empty; stale banner offline; error card |
| Month | Pageable month grid with plan marks and a late dot, chosen day's agenda below, Open day jumps to Day | Features/Planner/MonthView.swift | Yaad POST /planner/plans, tasks | loading skeleton; empty; stale banner offline; error card |
| View switch | Top-bar menu picks Day or Month; Week is not a menu item | Features/Home/PhoneHome.swift (topBar); Planner/PlannerPage.swift (PlannerMode) | - | - |
| Checklist | Today's tasks: n of m checked, Past due, Today, folded Done; tap ring ticks; swipe right ticks, swipe left messages the agent; hold copies title; ticked row settles into Done after 380 ms; Undo for 4 s | Features/Planner/ChecklistView.swift; TaskTicker.swift; TaskLogic.swift | Yaad PUT /planner/tasks/done; POST /planner/tasks | ChecklistSkeleton; empty; stale; error card; tick failure banner puts the tick back |
| Planner drawer | On now and next glance, switch Timeline or Checklist, mini month with plan dots and Today, Someday with its true count | Features/Planner/PlannerDrawer.swift; MiniCalendar.swift | Yaad POST /planner/plans, GET tasks | feed banner; error string |
| Plan sheet | Situation, Date, Time, Length, Local time, Where (opens Apple Maps, long press copies address), call row, Course, Kept by, Going, Attended, Notes | Features/Planner/PlanSheet.swift | Yaad (read); Apple Maps | - |
| Attended | Attended or Didn't attend once a plan has started; shown at once, put back with a reason banner if not saved; tap the chosen one clears it | Features/Planner/PlannerActions.swift (setAttended); Shared/Components/SheetActions.swift | Yaad PUT /planner/plans/attended | optimistic; attendedFailure banner |
| RSVP via agent message | Going or Not going opens the keeping agent's thread with Im going to or Im not going to TITLE on DATE ready in the composer; it never writes to Yaad | Features/Planner/PlannerActions.swift (tell, rsvpMessage); Home/PhoneHome.plannerMessage | Hath (the user then sends POST /messages) | hidden for retired agents and sources |
| Message agent | Opens the keeping agent's thread from a plan, task, sheet or swipe | Features/Planner/PlannerActions.swift (messageOwner) | - | hidden when the agent is not active |
| Join links | Join call for plans whose address, title, body or notes carry a Google Meet, Zoom, Teams, Webex, Whereby, FaceTime, BlueJeans, GoToMeeting, Jitsi or Around link; long press copies the link | Features/Planner/MeetingLink.swift; PlanSheet.swift | link opened with the system | - |
| Plan long-press menu | Details, Attended, Didn't attend, Going, Not going, Message agent, Join call, Directions | Features/Planner/DayView.swift (PlanMenu) | Yaad PUT attended | - |
| Task sheet | Opens, Closes, Done, Course, Owner, Last confirmed; Mark done and Message agent | Features/Planner/PlannerSheets.swift (PlanTaskSheet) | Yaad PUT /planner/tasks/done | tick failure banner |
| Day card | Tap a Month or Week day: how far it is, plans, free time, tasks closing, rows with status, Open day | Features/Planner/PlannerSheets.swift (DayCardSheet) | Yaad POST /planner/plans, tasks | loading; empty day |
| Someday | Open tasks with no close and plans with a start but no end, identical titles grouped, from the drawer or Checklist header | Features/Planner/PlannerSheets.swift (SomedaySheet) | Yaad POST /planner/tasks (no close), plans | loading; empty; error |
| Read-only boundary | No create, edit, delete or reschedule of plans or tasks anywhere; the only writes are tick and attended | Features/Planner/ | Yaad | - |

### Chat, threads, files in messages

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Chats list | Cards grouped Today, Yesterday, then date; name, time, last line (state replaces it while working), unread badge; search; long press: Open thread, Agent details; drawer filters All/Unread/Working/Waiting/Idle with counts | Features/Dadi/ChatsView.swift; ChatGroups.swift; ChatsDrawer.swift; ChatBadges.swift | Hath GET /threads, GET /agents | skeleton; No chats yet; no-match; error with Try again |
| Thread | Messages by day, agent text full width as markdown, user text in sage bubbles; scroll anchored to newest; caret button returns to newest; message preloaded on tap; notices and utterances hidden | Features/Thread/ThreadView.swift | Hath GET /agents/:id/messages (whole history, no limit) | empty text; loadError label; reloads on SSE reconnect |
| Markdown | CommonMark, GitHub tables, task lists, strikethrough, autolinks, LaTeX math (prices stay prices), highlighted code, images and SVG; links worded by host/path; long-press link preview | Shared/Components/AgentMarkdown.swift; LinkFormat.swift; MathDelimiters.swift; ChatLink.swift | - | - |
| box:// chips | A box:// link draws as a file-icon chip; tap opens the viewer, hold offers Open and Copy link; struck through and marked removed when Nas answers 404, rechecked once a minute | Shared/Components/BoxLink.swift; FileViewer.swift (FileChip, BoxFiles) | Nas GET /fs/stat | removed state |
| File viewer | QuickLook for a file (PDF, images, text, Office) with Share; a folder lists its entries and opens each; File removed; Try again | Shared/Components/FileViewer.swift | Nas GET /fs/stat, /fs/list, /fs/raw | loading; removed; error with Try again |
| Reply (hold) | Press and hold a message: Copy, Copy as Markdown, Reply (quote card above the composer, sent as a blockquote), Share, Show activity (agent messages); tap a quote to scroll to the original (matched by opening words) | Features/Thread/ThreadView.swift (actions, reveal); ReplyQuote.swift | Hath POST /messages | quote dismiss; original not in loaded history is a no-op |
| Thread composer | Message Dadi bar rides the tab accessory; tapping opens a keyboard-riding field with attach and send; draft, quote and files survive leaving the thread | Features/Thread/ThreadComposerBar.swift; DockAccessory.swift; ThreadDraft.swift | Hath POST /messages | sendError label; draft kept on failure |
| Router composer | Talk to Dadi over the page: Dadi chooses the agent; success toasts Sent to NAME (tap opens thread); failure keeps the draft, copies it to the clipboard and toasts | Features/Dadi/RouterDock.swift (RouterCompose); Shared/Components/Composer.swift; Home/PhoneHome.sendToRouter | Hath POST /router | second send waits while routing; failure toast |
| Uploads to Inbox | Staged photos and files upload to ~/Inbox/yyyy-mm/ then the message carries one box:// link per file before the text; a retry skips files already uploaded; each tile shows progress and its own error; limit 8 per message | Features/Camera/Inbox.swift; DraftFile.swift; Shared/Components/Composer.swift (FileStrip) | Nas POST /fs/upload | per-file upload state; failure keeps draft |
| Camera, photos, files | Plus menu: camera (pinch zoom, double-tap flip, torch, single or several mode), photo library, document picker | Features/Camera/CameraPanel.swift; CameraModel.swift; AttachMenu.swift; Thread/ThreadFilePickers.swift | - | permission and add-failure alerts |
| Status pill | Above the composer: working with tool-call count, or waiting on up to two targets plus N; nothing at rest. It does not say Needs your input; that tag sits on the agent's newest message (Needs your input or Blocked) | Shared/Components/AgentActivity.swift (ActivityLabel, ActivityPill); Thread/ThreadView.swift (standingTag) | Hath SSE wake_*; GET /agents/:id/messages, /wakes | hidden at rest |
| Live updates | New messages from Hath append in order with a haptic; thread marks read through newest seq on every device | Features/Thread/ThreadView.swift; Home/HomeView.swift (markRead) | Hath SSE message, thread_read; POST /agents/:id/read | reload on reconnect |
| Pinned host | Newest live browser and terminal of the agent as small previews above the thread; tap opens the task card; browsers re-read every 2 s | Features/Thread/HostPin.swift; PinnedTasks.swift | Nas GET /tasks, SSE /events, /browsers/:id/stream, /terminals/:id/capture | problem label |
| Dock behaviour | Tab bar minimises on scroll up in a thread; the thread bar lowers beside it; keyboard dismisses on drawer open, tab change, interactive scroll | Features/Home/PhoneHome.swift (tabBarMinimizeBehavior, dismissKeyboard) | - | - |

### Agents

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Agent sheet | Name, one situation line, facts (parent, job, answer clock, counts), one rail (Reply or Open thread, Stop), helper tasks, routines and reminders, wakes, charter; tap a parent or target to switch agent | Features/Agent/AgentSheet.swift; AgentFacts.swift; AgentBrief.swift; AgentLink.swift | Hath GET /agents, /messages, /wakes; Nas GET /tasks | skeleton; per-section error labels |
| State dot | Sage pulse working, tide waiting, ring overdue or stopped, none at rest, with VoiceOver words | Shared/Components/AgentActivity.swift (StateDot) | Hath GET /agents, SSE wake_* | - |
| Wakes | Newest first by page, one open at a time with messages, model turns, tool calls (full result fetched on demand) and Hath notes; running wake updates live | Features/Agent/WakeTimeline.swift; WakeRow.swift; WakeEntries.swift; WakeFormat.swift | Hath GET /agents/:id/wakes, /wakes/:id, /logs/:id; SSE wake_* | WakeSkeleton; empty; stale; read errors |
| Stop agent | Stop confirms in place (Ends the run and its helper tasks; Stop or Keep going); Hath lists tasks it could not halt | Features/Agent/StopRow.swift; AgentSheet.stopAgent | Hath POST /agents/:id/stop | Stopping...; haltFailed lines; error text |
| Routines and reminders | Read each with cadence and next run; Cancel with confirm. No editor | Features/Agent/RoutinesSection.swift; RoutineFormat.swift | Hath GET /agents/:id/routines, DELETE /routines/:id, /reminders/:id; SSE schedules_changed | loading; hidden when empty; failure text |
| Helper tasks | Rows with state capsule, purpose, location; tap opens the task sheet (an asleep task is inert) | Features/Agent/HelperTasks.swift; TaskRow.swift | Nas GET /tasks, SSE /events | error label |
| Task sheet | Facts and state, Pause or Resume, Stop task (confirms; halts through Hath and tells the agent); browser or terminal shown live | Features/Agent/TaskSheet.swift | Nas POST /tasks/:kind/:id/pause, /resume; Hath POST /agents/:id/sessions/:task/halt | problem label; confirmation |
| Live browser and terminal (watch only) | Browser: H.264 stream in a window frame showing the active tab address. Terminal: last 400 lines following the end. Takeover is NOT supported on Khisso: there is no input path; the viewer cannot click, type, or send keys. What exists is watching, Pause or Resume, Stop task, and messaging the owning agent | Features/Agent/BrowserView.swift; BrowserWindow.swift; H264.swift; TaskSheet.swift | Nas GET /browsers/:id/stream, /terminals/:id/capture | stream failure label |
| Charter | Charter as an expander with token estimate | Features/Agent/CharterRow.swift | Hath GET /agents (charter on the record) | - |
| Run-failed toast | A wake that ends failed toasts the agent's name; tap opens its sheet | Features/Home/PhoneHome.swift | Hath SSE wake_ended | - |

### Files

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| File viewer | See Chat: box:// chip, QuickLook, folder list, Share | Shared/Components/FileViewer.swift | Nas GET /fs/stat, /fs/list, /fs/raw | removed; error; loading |
| Nas file API | The only Nas file calls are stat, list, raw download and multipart upload; there is no file browser, search or tree entry | Shared/API/NasClient.swift | Nas /fs/stat, /fs/list, /fs/raw, /fs/upload | ServiceError with service code |

### Chaavi

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Browse and search | Folders with counts, items favorites first then by name; breadcrumb; search across the vault; kind filter from the drawer (All items, Favorites, Logins, Notes, others) | Features/Chaavi/ChaaviPage.swift; Breadcrumb.swift; FolderTree.swift; ChaaviStore.swift | Chaavi GET /v1/items, /v1/folders | skeleton; empty; error label |
| Item detail | Sheet with username, masked password with reveal, one-time code with countdown, website; rail: copy and open | Features/Chaavi/ChaaviPage.swift (item sheet) | Chaavi POST /v1/items/:id/reveal, /totp | error text |
| Face ID lock | Every reveal or copy asks Face ID or Touch ID, held 5 minutes; Lock now in the drawer | Features/Chaavi/ChaaviPage.swift (lock); ChaaviDrawer.swift | LocalAuthentication | Refused message |
| Copy | Copy password, username, code; clipboard is local-only and clears after 90 s; swipe right copies password; long press menu also has Open site | Features/Chaavi/ChaaviPage.swift | Chaavi POST /v1/items/:id/reveal | toast |
| Favorite and delete | Star or unstar; delete after confirmation (swipe left or menu) | Features/Chaavi/ChaaviPage.swift; ChaaviStore.swift | Chaavi PATCH /v1/items/:id, DELETE /v1/items/:id | store.error |
| New item | Login (generated password with length and symbols, or typed; website, username, one-time-code key) or secure note; folder, star, notes | Features/Chaavi/NewItemSheet.swift | Chaavi POST /v1/items, POST /v1/generate | refusal shown in sheet |
| Site icons | Icon per domain via Chaavi's proxy; failure or generic image keeps the letter tile; failed reads retried next time | Features/Chaavi/SiteIcons.swift | Chaavi GET /icons/:domain/icon.png | letter tile |
| Live | Vault reloads when Chaavi announces a change | Features/Chaavi/ChaaviStore.swift; Shared/API/LiveData.swift | Chaavi SSE /v1/events | - |

### Ghar

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Overview | What is on at a glance, All off, Evening, tag chips, tag with switch, brightness and tiles; tap tile toggles, hold opens the light sheet, tap a tag name opens the tag page | Features/Ghar/GharPage.swift; GharControls.swift; GharLayout.swift | Ghar GET /devices, SSE /changes, POST /devices/:id/command | skeleton; No devices yet; error label |
| Light sheet | On or off, brightness pill, warmth and color sliders, preset swatches, tags menu (New tag), rename | Features/Ghar/LightSheet.swift | Ghar POST /devices/:id/command, PATCH /devices/:id | command put back with a toast on refusal |
| Tags (no rooms) | Devices carry any number of tags and show under each; the tag page has a group brightness drag, rename, add lights, delete (devices stay). There is no room concept | Features/Ghar/TagPage.swift; GharStore.swift | Ghar POST /tags, /tags/:id/devices, PATCH /tags/:id, DELETE /tags/:id | toast per failed change |
| Scenes | All off and Evening (every light at one brightness in warm white); also from the drawer | Features/Ghar/GharStore.swift; GharDrawer.swift | Ghar POST /devices/:id/command | toast |
| Ghar drawer | Everywhere and every tag with what is on and an inline switch | Features/Ghar/GharDrawer.swift | Ghar | error label |

### System

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Overview | Rings for processor, memory, disk and uptime | Features/System/SystemPage.swift (overview) | Nas GET /status (every 2 s while open) | skeleton; stale banner; module banner; error card |
| Services | Health card per module; hold: Show its errors or Copy status | Features/System/SystemPage.swift | Nas GET /status | same |
| Drives | Model, free space, used bar (red over 85 percent), mount | Features/System/SystemPage.swift | Nas GET /status | same |
| Tasks | Browser and terminal helper tasks not asleep, with owner; tap opens the task sheet | Features/System/SystemPage.swift; Agent/TaskRow.swift | Nas GET /tasks, SSE /events | hidden when empty |
| Devices on dadi | Every device but the box, online first; hold: Copy address or name. Read-only | Features/System/SystemPage.swift; SystemStore.swift | Nas GET /clients (every 2 s) | hidden when empty |
| Recent errors | Latest error log lines grouped; narrow to a module; tap for the raw JSON line; hold copies the line | Features/System/SystemPage.swift; SystemStore.swift | Nas GET /logs?level=error (every 10 s) | error state |
| System drawer | Jump to a section | Features/System/SystemDrawer.swift | - | - |

### Toasts, haptics, notifications

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Toasts | Glass cards 64 pt from the top, 5 s hold, same key replaces, tap runs its action: routed, router failed, router send failed, wake failed, side problem (Chats may be out of date) | Shared/Components/Toasts.swift; Home/PhoneHome.swift | - | - |
| Ghar toasts | Ghar keeps its own Toaster for failed changes | Features/Ghar/GharStore.swift:17 | - | - |
| Haptics | 39 sensoryFeedback sites: selection on tabs, drawer and view switch; success on routed send; light impact on send and receive; warning on Stop; tick and undo | grep sensoryFeedback in Features and Shared | - | - |
| Notifications | None. No UNUserNotificationCenter, no push registration, no background fetch; Hath news reaches the phone only while the app is open | - | - | - |

### Apple Watch app

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Talk to Dadi | Tap the mark, dictate or scribble; words go to the router through the phone; status idle, routing, Sent to NAME, or the failure | DadiWatch/DadiPage.swift; WatchStore.swift | WatchConnectivity then Hath POST /router | idle; routing; sent; failed (tap clears) |
| Today | Plan on now with progress, up next with countdown, rest of day (declined muted), checklist where a tap ticks or takes the tick back; Past due flag | DadiWatch/TodayPage.swift | WatchConnectivity then Yaad plans, tasks, PUT /planner/tasks/done | Open dadi on your iPhone; Nothing planned; No tasks today; tick put back with reason |
| Agents | Latest threads with unread, state, and Needs your input or Blocked; open one for the latest message and a dictated reply | DadiWatch/AgentsPage.swift | WatchConnectivity then Hath GET /threads, /agents, POST /messages | Open dadi on your iPhone; reply Sent or error |
| Box | Healthy or which modules are down, updated time, iPhone not nearby | DadiWatch/BoxPage.swift | WatchConnectivity (snapshot from Hath/Nas) | placeholder; iPhone not nearby; problem text |
| Phone relay | Phone answers watch requests, pushes a snapshot as application context when something changed or the app comes forward, restarts the node if the watch woke it | Features/Watch/WatchRelay.swift; Shared/Watch/WatchLink.swift | Hath, Yaad | request timeout error to the watch |
| Not on the watch | No complications, no widgets, no notifications, no haptics of its own, no direct network, no markdown rendering (math read as Unicode) | DadiWatch/ | - | - |

### Widgets, Live Activities, App Intents, Shortcuts

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| None | No WidgetKit, ActivityKit, App Intents, App Shortcuts, Share extension, URL scheme or onOpenURL handling in any target (grep verified) | app/project.yml targets: Dadi, DadiWatch, DadiTests, DadiUITests | - | - |

### Theming and motion

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Light and dark | Colour tokens are asset-catalog colour sets with dark variants; no in-app override | Assets.xcassets (Bone, Ink, Sage, Tide, Late, Slab families); Shared/Design/Design.swift | - | - |
| Tokens and type | Named colours (bone, ink, sage, tide, late, danger, slab), Noto Sans Gujarati for the wordmark with ink-centring | Shared/Design/Design.swift; Fonts/NotoSansGujarati.ttf | - | - |
| Motion | Motion.settle (0.55 s), snap (0.32 s), pop, breath; FieldBloom ambient background | Shared/Design/Design.swift; FieldBloom.swift; Reveal.swift | - | - |
| Reduce Motion | Honoured in 13 files: sheen, skeleton, FieldBloom, reveal and router mark hold still | grep accessibilityReduceMotion | - | - |
| Dynamic Type | Text styles are used widely, but 122 fixed .system(size:) fonts do not scale and there is no dynamicTypeSize handling | grep .system(size:) | - | gap |
| Reduce Transparency | Honoured only by the scroll-edge veil | Shared/Components/ScrollEdge.swift | - | - |

### Accessibility

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| Labels and hints | 72 accessibilityLabel sites; state dot reads Working, Waiting answer overdue, Idle stopped; unread badge reads N unread; activity pill updatesFrequently | grep accessibilityLabel; Shared/Components/AgentActivity.swift | - | - |
| Touch targets | Icon buttons are 44 pt or padded to it | Features/ (frame(minHeight: 44)) | - | - |
| Identifiers | Only 3 accessibilityIdentifiers (chat-card, connecting-wordmark, connecting-forget) for UI tests | grep accessibilityIdentifier | - | - |

### Dev and test harness

| Capability | What the user can do | Where in code (path) | Backend/API it uses (Hath/Yaad/Nas/Chaavi/Ghar route or SSE event) | States covered (loading/empty/offline/error) |
| --- | --- | --- | --- | --- |
| PreviewHarness | XCTest that mounts 70-odd scenes (pages, sheets, drawers, states) over a stubbed *.dadi URLProtocol with typed fixtures, shot to PNG; live mode passes reads and refuses writes | DadiTests/PreviewHarness.swift | stubbed Hath, Yaad, Nas, Ghar, Chaavi | scenarios: normal, asking, flaky, dead; HATH state list |
| Unit suites | 291 tests over setup codes, errors, events, planner layout, task logic, timeline items, folders, Chaavi items, Nas status, agent facts, wakes, routines, links, math, replies, pinned tasks, files and camera drafts | DadiTests/*.swift | - | - |
| ScreenshotTour | Read-only UI tour of the installed app on live data (light and dark, plus the Connecting screen with -holdConnecting); attaches a shot per screen | DadiUITests/ScreenshotTour.swift | live | - |
| khisso-tools | check.sh, check-ios.sh, tests.sh, tests-unit.sh, tests-device.sh, shots.sh, shots-ui.sh, deploy.sh, lib.sh (one heavy job at a time); the Mac has no simulator runtime so unit tests run on the tethered iPhone | planner-ui-2026-11-15/khisso-tools/ | - | - |
| CI | go vet and test, xcframework, DadiTunnel compile, DadiTests in the Simulator, unsigned device build with the watch app; DadiUITests and PreviewHarness do not run in CI | .github/workflows/ci.yml | - | - |

## Not supported (by design or yet)

- Takeover of an agent's browser or terminal: not supported (watch only; no input path). Pause, Resume, Stop task and messaging the agent are the controls (Features/Agent/TaskSheet.swift).
- Pause or Resume an agent: only Stop exists; Pause and Resume are for helper tasks (Features/Agent/AgentSheet.swift rail).
- Create, edit, delete or reschedule plans and tasks: Planner is read-only except tick and attended (Features/Planner/PlannerActions.swift).
- Edit a Chaavi item: create, favorite and delete only (Shared/API/ChaaviClient.swift has no update).
- Forget this device while online: Forget exists only on the Connecting screen (Features/Join/ConnectingView.swift); there is no settings page.
- Push or local notifications, widgets, Live Activities, App Intents, Shortcuts, Share extension, URL scheme, watch complications: none.
- Offline reads: no on-disk cache; a relaunch offline shows Connecting, and only an already-loaded session shows stale data.
- iPad and Mac: iPhone only (TARGETED_DEVICE_FAMILY 1, Mac designed-for-iPhone off).
- Message history paging and in-thread search: GET /messages is read whole, no limit (Features/Thread/ThreadView.swift load).
- Ghar rooms: tags only; no scenes beyond All off and Evening; no automation editing.
- A file browser over Nas: box:// links, Inbox uploads and the viewer only.
- Dynamic Type scaling for 122 fixed-size fonts; dark mode and Light cannot be forced in app.
- Dead code: PlannerWidget (Features/Planner/PlannerWidget.swift), ThreadRow (Features/Home/HomeView.swift:46), YaadClient.counts (Shared/API/YaadClient.swift:65), HathClient.agent(_) (Shared/API/HathClient.swift:49) have no production caller.
- Stale doc comment: ThreadView says a message swipes right to quote; no gesture exists, quoting is the hold menu (Features/Thread/ThreadView.swift:7).

## Shared UI ecosystem

Every file in `app/Dadi/Shared/Components` plus `Shared/Design`:

| File | What it is for | Used by |
| --- | --- | --- |
| Agent.swift | one-line message previews and agent naming | Chats list, Thread quote card, watch |
| AgentActivity.swift | StateDot, ProcessingMark, working sheen, ActivityLabel, ActivityPill | Chats, Thread, Chats drawer, watch |
| AgentMarkdown.swift | markdown renderer and InlineMarkdown for user bubbles | Thread, wakes, routines, charter |
| BoxLink.swift | box:// parsing and building | Thread, Inbox, FileViewer, watch |
| ChatLink.swift | link styling for markdown | AgentMarkdown |
| CheckCircle.swift | animated round checkbox | Checklist, task sheet |
| Composer.swift | message field with send, plus FileStrip | router composer (FileStrip also in Thread) |
| DetailSheet.swift | shared sheet anatomy (header, facts, rail, inset cards) and SheetLayout | plan, task, agent, Chaavi item, System log line |
| Expandable.swift | the app's one disclosure row | wakes, routines, charter, Someday, Checklist done |
| FileViewer.swift | FileChip, BoxFiles, boxLinks modifier, QuickLook sheet | Thread, agent sheet |
| FittedSheet.swift | sheet sized to content | Planner, Ghar tag, Chaavi |
| Frosted.swift | frostedBacking behind glass | Home, Thread, dock |
| LinkFormat.swift | how links are worded | AgentMarkdown, watch |
| MathDelimiters.swift | thaali's single-dollar math rule | AgentMarkdown, UnicodeMath, watch |
| ScrollEdge.swift | progressive blur under floating glass | Chats, Thread only |
| SheetActions.swift | ActionRail, ChoiceControl, RailItem | plan, task, agent, Ghar, Chaavi sheets |
| SheetKit.swift | SituationLine, SheetHeader, FactRow, InsetCard | all sheets and System |
| SkeletonBar.swift | single loading bar | Planner skeletons |
| States.swift | EmptyState, SkeletonRows, OfflinePill, StaleBanner, ModuleBanner, ErrorCard | every page |
| TabReselect.swift | tab re-tap detection and reset rules | Home |
| Toasts.swift | Toast, Toaster, ToastStack | Home, Ghar |
| UnicodeMath.swift | LaTeX to Unicode for previews | Agent previews, watch |
| Design/Design.swift, FieldBloom.swift, Reveal.swift | Motion, Gujarati ink centring, ambient field, Arrive and reveal transitions | all pages; Arrive used by WakeRow only |

### Duplicated one-offs that should be shared (for the architecture overhaul)

| Pattern | Finding | file:line |
| --- | --- | --- |
| Two composers | Composer.swift:14 (router) vs ThreadComposerBar.swift:1 (thread) both build field, attach and send; unify behind one composer | Features/Thread/ThreadComposerBar.swift:41, Shared/Components/Composer.swift:14 |
| Two toast stacks | Home's Toaster and Ghar's private Toaster show separate stacks | Features/Home/PhoneHome.swift:42, Features/Ghar/GharStore.swift:17 |
| Inline error label | 20+ copies of Label(error, systemImage: exclamationmark...) in danger ink; should be one InlineError | Features/Dadi/ChatsView.swift:42, Ghar/GharPage.swift:263, Agent/AgentSheet.swift:133, Agent/TaskSheet.swift:77, Agent/TaskRow.swift:138, Agent/WakeRow.swift:78, Agent/WakeEntries.swift:194, System/SystemDrawer.swift:62, Thread/HostPin.swift:37, Thread/ThreadView.swift:92, Chaavi/NewItemSheet.swift:93, Camera/CameraPanel.swift:210, Join/JoinView.swift:201 |
| Hairline divider | Rectangle().fill(.rule).frame(height: 1) row separators repeated | Features/Agent/HelperTasks.swift:22, System/SystemPage.swift:99, System/SystemPage.swift:117, Planner/PlannerFeed.swift:35, Planner/DayView.swift:175 |
| Search field | Glass search field with magnifier and clear button built twice | Features/Dadi/ChatsView.swift:98, Chaavi/ChaaviPage.swift:85 |
| Reconnect backoff | Two copies of the 1 s to 30 s SSE reopen loop | Features/Home/HomeView.swift:224, Shared/API/LiveData.swift:57 |
| Drawer rows | Each drawer has its own row builder | Features/Planner/PlannerDrawer.swift:148, Ghar/GharDrawer.swift:66, Chaavi/ChaaviDrawer.swift:77, Dadi/ChatsDrawer.swift:36 |
| Sheet anatomy | LightSheet and TaskSheet use SheetHeader and SheetLayout directly instead of DetailSheet; TagPage and NewItemSheet use their own layout | Features/Ghar/LightSheet.swift:5, Agent/TaskSheet.swift:7, Ghar/TagPage.swift, Chaavi/NewItemSheet.swift:8 |
| Thread row twin | Chat card and the unused ThreadRow draw the same row | Features/Dadi/ChatsView.swift:119, Features/Home/HomeView.swift:46 |
| Swipe row | Hand-built swipe in Chaavi while Checklist uses swipeActions | Features/Chaavi/ChaaviPage.swift:237, Planner/ChecklistView.swift:299 |
| Copy to clipboard | Five ad hoc UIPasteboard calls, one local-only with expiry | Features/Chaavi/ChaaviPage.swift:225, System/SystemPage.swift:330, Planner/PlanSheet.swift:127, Planner/ChecklistView.swift:318, Thread/ThreadView.swift:236 |
| Skeletons | Planner has four bespoke skeleton views beside SkeletonRows | Features/Planner/PlannerFeed.swift:30-88, Agent/WakeSkeleton.swift:5 |
| TapRow vs FactRow | TapRow wraps FactRow with a tap and copy menu, private to the plan sheet | Features/Planner/PlanSheet.swift:94 |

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
