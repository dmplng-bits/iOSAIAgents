# AIAgentTestbed

A SwiftUI iOS learning project that runs natural language commands through **five different AI backends** side‑by‑side — keyword matching, Core ML, Apple Intelligence, Claude API, and a ReAct tool‑calling agent — so you can compare how each one parses the same input and what it costs in latency, privacy, and capability.

Built on iOS 26.4+ (the minimum for the Foundation Models token-usage and context APIs introduced at WWDC 2026), Swift Concurrency, the `@Observable` macro, and App Intents. Every cloud call is gated behind PII detection, rate limits, prompt sanitization, and explicit consent.

## Why this exists

I wanted a single app where I could type `"open item Nike Air Max"` or `"filter by red shoes"` and watch five very different AI strategies try to turn that sentence into a real navigation action. The app is intentionally narrow — parse command → navigate tabs, filter a list, open a detail — so the interesting part is the **backend comparison**, not the feature set.

It doubles as a sandbox for the privacy and safety patterns I think every agent app should ship with by default.

## The five backends

| Backend | Where it runs | Cost | Notes |
|---|---|---|---|
| **Keyword Matcher** | On‑device | Free | Regex + keyword rules. Instant. The honest baseline. |
| **Core ML Classifier** | On‑device | Free | Scaffold for an `MLTextClassifier`. Swap in a trained `.mlmodel` to activate. |
| **Apple Intelligence** | On‑device | Free | `LanguageModelSession` via Foundation Models. iOS 26.4+. |
| **Private Cloud Compute** | Apple private cloud | Free | Apple's server model via `PrivateCloudComputeLanguageModel`. 32K context, no API key, end‑to‑end private. iOS 26.4+. |
| **Claude API** | Anthropic cloud | Paid | Single Messages API call to Claude Haiku. Requires an API key. |
| **ReAct Agent** | Anthropic cloud | Paid | Multi‑turn ReAct loop: Claude reasons, calls tools (web fetch, navigation, shortcut runner), observes, iterates up to 10 steps. |

All five implement a common `AgentEngine` protocol, so the console just swaps instances and the rest of the UI doesn't know the difference.

## Privacy & safety gates

Every command that leaves the device passes through a pipeline of checks:

- **PII Detector** — scans for emails, phone numbers, SSNs, credit cards, addresses. If it finds anything, the send is paused and the user sees redacted previews with explicit Send Anyway / Cancel buttons.
- **Prompt Sanitizer** — strips obviously adversarial content and truncates oversized prompts before they hit the wire.
- **Rate Limiter** — per‑session cloud call cap with running token estimate and visible pill badge in the console.
- **Consent Manager** — ReAct tools (web fetch, shortcut runner, etc.) require first‑time consent per category. Dismiss the sheet and the gate reappears next time.
- **Keychain Manager** — Claude API key lives in the Keychain, never in UserDefaults, never in the log.
- **Network Logger** — every outbound request is recorded with timestamp, endpoint, payload size, and status. Viewable in the Network Transparency screen.
- **Privacy Mode** — global switch that blocks all network‑requiring engines at the model picker level.
- **Auto‑delete on background** — optional setting that wipes the activity log whenever the app leaves the foreground.

## Project layout

```
AIAgentTestBed/
├── AIAgentTestbedApp.swift        # App entry, environment injection
├── ContentView.swift              # Tab shell + persistent AgentConsoleView overlay
├── AppIntents/                    # Siri / Shortcuts integration
│   ├── AgentShortcuts.swift
│   ├── FilterItemsIntent.swift
│   └── NavigateToTabIntent.swift
├── Engines/                       # The five backends behind a shared protocol
│   ├── AgentEngine.swift
│   ├── KeywordMatchEngine.swift
│   ├── CoreMLEngine.swift
│   ├── FoundationModelsEngine.swift
│   ├── ClaudeAPIEngine.swift
│   ├── ReActEngine.swift
│   └── Tools/                     # Tools the ReAct loop can call
│       ├── AgentTool.swift
│       ├── NavigationTool.swift
│       ├── ShortcutRunnerTool.swift
│       └── WebFetchTool.swift
├── Models/
│   ├── AIModelOption.swift        # Backend enum + metadata (privacy tier, cost, etc.)
│   ├── AgentAction.swift          # Parsed command result
│   └── AgentLogEntry.swift        # One row in the activity log
├── Safety/                        # Privacy & safety pipeline
│   ├── PIIDetector.swift
│   ├── PromptSanitizer.swift
│   ├── RateLimiter.swift
│   ├── ConsentManager.swift
│   ├── PrivacyManager.swift
│   ├── KeychainManager.swift
│   └── NetworkLogger.swift
├── ViewModels/
│   └── AgentViewModel.swift       # @Observable state, command dispatch, navigation
└── Views/
    ├── HomeTabView.swift          # Hero card + backend list
    ├── ListTabView.swift          # Sample list the agent navigates
    ├── DetailView.swift
    ├── AgentConsoleView.swift     # Persistent bottom console (model picker + input)
    ├── ModelPickerView.swift
    ├── SettingsTabView.swift      # API key entry, toggles
    ├── PrivacyDashboardView.swift
    ├── NetworkTransparencyView.swift
    ├── ActivityLogView.swift
    └── ConsentGateView.swift
```

## Building from source

### Prerequisites

| Requirement | Version | Notes |
|---|---|---|
| macOS | 14 Sonoma or later | Needed to run Xcode 15+ |
| Xcode | 27.0 or later | Ships the iOS 26.4 SDK with the Foundation Models token-usage and Private Cloud Compute APIs |
| iOS Deployment Target | 26.4 | Required for the Foundation Models `tokenCount`/`usage` APIs and the Private Cloud Compute backend |
| Anthropic API key | optional | Only required for the Claude API and ReAct backends. Get one at [console.anthropic.com](https://console.anthropic.com) |
| Apple Developer account | optional | Free account is fine. Only needed to run on a physical device |

### Clone the repo

```bash
git clone https://github.com/<your-username>/AIAgentTestBed.git
cd AIAgentTestBed
```

### Open and run in Xcode

1. Double‑click `AIAgentTestBed.xcodeproj` (or run `open AIAgentTestBed.xcodeproj` from the terminal).
2. Wait for Xcode to finish indexing. Swift Package Manager will resolve any dependencies automatically on first open.
3. In the top toolbar, choose the `AIAgentTestBed` scheme and pick a destination:
   - **Simulator:** any iPhone 15 Pro or newer running iOS 26.4+ to exercise Apple Intelligence and Private Cloud Compute.
   - **Device:** plug your iPhone in, select it from the destination menu, and make sure it's unlocked and trusted.
4. Press **⌘R** (or Product → Run) to build and launch.

### Running on a physical device (signing)

If you're running on a real iPhone for the first time:

1. In Xcode, select the project in the navigator, pick the `AIAgentTestBed` target, and open the **Signing & Capabilities** tab.
2. Change the **Team** dropdown to your Apple ID (a free personal team is fine).
3. Change the **Bundle Identifier** to something unique — for example `com.yourname.AIAgentTestBed`. The default bundle ID won't be available to you.
4. Build and run. The first launch will fail with "Untrusted Developer" — on the phone go to **Settings → General → VPN & Device Management**, find your certificate, and tap **Trust**.

### Building from the command line

If you'd rather not open Xcode:

```bash
# Build for the iOS simulator
xcodebuild \
  -project AIAgentTestBed.xcodeproj \
  -scheme AIAgentTestBed \
  -destination 'platform=iOS Simulator,name=iPhone 15' \
  build

# Run tests
xcodebuild \
  -project AIAgentTestBed.xcodeproj \
  -scheme AIAgentTestBed \
  -destination 'platform=iOS Simulator,name=iPhone 15' \
  test
```

### First‑run setup inside the app

1. **Paste your Claude API key.** Open the **Settings** tab → tap the API key row → paste your key. It's written to the iOS Keychain, never to UserDefaults or disk. You can leave this blank and still use the three on‑device backends.
2. **Pick a backend.** Tap the model chip in the bottom console to open the picker. Each entry shows a privacy tier (on‑device vs cloud) and an estimated cost per call.
3. **Run a command.** Type something like `open item Nike Air Max` and send. The Home tab's selected‑backend card updates live.
4. **Approve consent the first time a ReAct tool fires.** Web fetch and shortcut runner each prompt for one‑time consent the first time the agent tries to use them.

### Optional: plug in your own Core ML classifier

The Core ML backend ships as a scaffold. To activate it:

1. Train a text classifier with **Create ML** (Xcode → Open Developer Tool → Create ML → Text Classification).
2. Drop the resulting `.mlmodel` file into the `AIAgentTestBed` target.
3. Update `CoreMLEngine.swift` to load your model by name.

### Example commands to try

```
go home
show me the list
open item Nike Air Max
filter by red shoes
navigate to settings
say hello world
```

The Example Commands card on the Home tab is the canonical list. Each backend will handle these with wildly different speed, accuracy, and honesty about what it can't do.

### Troubleshooting

| Symptom | Fix |
|---|---|
| `No account for team` in the signing tab | Add your Apple ID under Xcode → Settings → Accounts |
| `Bundle identifier is not available` | Change the bundle ID to something unique like `com.<yourname>.AIAgentTestBed` |
| Claude backend returns `401 Unauthorized` | Your API key is wrong or expired. Re‑paste it in Settings. |
| Apple Intelligence backend is greyed out | You're on iOS < 26, or Apple Intelligence isn't enabled on your device |
| Build fails with `Swift Concurrency` errors | You're on Xcode 14. Upgrade to 15 or later. |
| App launches but the console input is hidden | Kill and relaunch — the persistent bottom overlay needs a clean lifecycle on first install |

## What I learned building it

- `@Observable` only tracks **stored** properties. A computed property that reads `UserDefaults` on every get will never trigger view updates — you have to store the value and persist it in `didSet`. This bit me when the Home tab refused to reflect model picker changes in the console.
- A ReAct loop is surprisingly little code once you separate the `AgentTool` protocol from the dispatcher. The hard part is the prompt and the stop condition.
- PII detection in Swift is easy to prototype with `NSRegularExpression` but impossible to get right without a real dataset. The detector in this repo is intentionally conservative — better to flag a false positive than leak a real SSN.
- Designing the privacy pipeline first and bolting the agent on second is a much nicer order than the reverse.

## License

MIT. See `LICENSE`.

## Acknowledgments

Built as a personal learning project.
