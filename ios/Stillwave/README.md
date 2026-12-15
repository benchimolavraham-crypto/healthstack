# Stillwave: an offline meditation & sleep app for iPhone

Stillwave is a native SwiftUI + AVFoundation app for personal use. It's inspired by
light-and-sound meditation apps such as Lumenate, but it's built around what the evidence
supports (see [SCIENCE.md](SCIENCE.md)) and **it never strobes**.

![Stillwave screens: onboarding, practices, evidence, settings and a sleep session](screenshots.jpg)

* **Completely offline.** No accounts, subscriptions, ads, analytics, network code or
  third-party dependencies. All sound and music is synthesised live on the device. Guidance
  is played from bundled natural-voice recordings when they are present, or spoken by
  iOS's built-in text-to-speech.
* **Personal quiz:** after the health & safety check, four quick taps (goal, when you'll
  listen, experience, optional voice and sound preferences) suggest a practice and its
  starting length, breath, beat and chant, with a one-line reason. Home tags it
  "Recommended for you"; your own saved settings are never overwritten unless you choose.
  Skippable, stored only on the iPhone, and retaken from Settings › Sessions.
* **Five practices:** Meditate, Sleep, Deep Relaxation, Stress Relief and Focus.
  Each can be **guided** (original scripts, spoken by an on-device voice) or **unguided**
  (silence, with optional interval bells).
* **Quick start row on Home:** a meditation **Timer** (silence, soft rain, deep surf or
  bowls; a bell to begin and end, optional interval bells every 1, 2, 5 or 10 min) and your
  **favorites**. Any setup can be saved with "Save as favorite"; tap one to open it ready to
  start, press and hold to rename or delete. Kept as JSON on the iPhone only; the free
  version keeps 3, Premium any number.
* **Programs:** three short daily courses, reached from one row on Home: a 7-day sleep
  reset, a 7-day stress reset and a 5-day focus builder. Each day has a title, a one-line
  intention and a preset session that builds gently. One new day opens per calendar day;
  a day counts once its session finishes. Day 1 of each is free; the rest come with
  Premium or 3 credits. Progress is kept on the iPhone only.
* **Sleep stories:** four original bedtime stories (a night train through snowy
  mountains, a lighthouse keeper's evening, a garden after rain, a slow river barge), about
  ten minutes each, chosen under Sleep › Guidance › "What to hear". They're read slowly
  under the sound bed, then the session fades as usual.
* **Pomodoro for Focus (optional):** rounds of 25 / 5 or 50 / 10 minutes (1–4 rounds),
  a soft bell at each change, the sound sinking almost to silence during breaks, and
  "Focus 2 of 4" / "Break" with a block countdown in the player.
* **Guidance written like a real guide's:** original scripts built on techniques that
  experienced teachers share (permissive language, pacing then leading, Yoga Nidra body
  rotation, counted deepeners, cognitive shuffling for sleep, RAIN, physiological sighs).
  The pauses stretch as a session goes on, and short sessions leave parts out rather than
  rushing. See [GUIDE_CRAFT.md](GUIDE_CRAFT.md).
* **Natural guide voices:** two neural voices (Willow and Rowan) rendered offline with the
  open-source Kokoro model and stored in the app, or any iPhone voice.
* **Generative music:** Ambient (slow, drifting chords), Bowls (drone and singing bowls),
  Melodic (chords with a sparse, gentle melody) and Trance drum (a soft ~4 beats-per-second
  frame-drum pulse, not offered for Sleep). It never loops, sits in a hall reverb, ducks
  under the voice and follows the research profile of sleep music.
* **Beat and chant layers:** a beat (slowing Heartbeat, slow Tribal groove or ~4/s Shamanic
  drum) and a wordless chant (women's Choir or a Mongolian-style Throat drone with
  overtone whistle) sung on each out-breath. Each mode has research-based defaults; see
  SCIENCE.md §14.
* **Adjustable duration** (1–180 min), breathing pace, sound mix and fade-out length.
* **Generated audio:** binaural beats (carrier 120–400 Hz, beat 1–40 Hz, with band presets and a per-mode "beat journey") and white, pink
  and brown noise, mixed in real time. The bed ducks under the voice, and a soft synthesised
  bell can open and close sessions.
* **Gentle light (optional):** a breathing screen glow, or the rear flashlight as a
  *non-strobing* ambient light. It's capped in brightness and changes no faster than one
  smooth swell every 5 seconds.
* **Gradual fade-out** of sound and light (up to 30 min for Sleep), then everything stops.
* **Safety:** a photosensitivity warning gates the flashlight. Sessions can be stopped
  instantly with the always-visible **End** button, by shaking the phone, or from the lock
  screen. Sessions pause automatically when headphones disconnect or a call arrives. The
  flashlight turns off automatically when the phone is warm, the battery is low, the app
  leaves the screen, a time limit is reached, or the session ends.
* **Premium dark interface:** serif display type, deep gradients and a breathing orb.
  It respects Reduce Motion.
* **Evidence tab:** a summary of the research, with sources, inside the app.
* **Progress, on-device:** a streak / minutes row on Home opens History: current and best
  streak, total minutes, sessions this week, a 7-day / 8-week bar view, and every session
  (finished or ended early).
* **Mood check-in (optional):** "How do you feel now?" on the session summary, one tap and
  an optional short note, kept with that session in History. Never required.
* **Daily reminder (optional):** Settings › Reminders schedules a gentle "Time to unwind"
  local notification at the time you choose.
* **Wake me gently (optional, off by default):** on the Sleep setup screen (or Settings ›
  Sessions), pick a wake time. Over the last 10–20 minutes, singing bowls and soft bells
  rise slowly and, if the screen is on, a warm glow brightens (never flashing; off when the
  health check restricts light). An optional very quiet brown noise keeps the app awake after
  the session so the sunrise can play. A backup alarm is set too: an AlarmKit alarm on iOS 26+,
  otherwise a time-sensitive notification with two repeats. Changing or turning off the time
  replaces or cancels it (`Session/GentleWake.swift`, `Views/GentleWakeViews.swift`).
* **Apple Health (optional):** Settings › Apple Health › "Save to Apple Health" writes each
  finished session as Mindful Minutes. Write-only; permission is asked only when you turn
  it on (HealthKit entitlement in `Stillwave/Stillwave.entitlements`).
* **Siri, Shortcuts, widgets and the Lock Screen:** "Start sleep in Stillwave" (and Start
  Stress Relief, Focus, Meditate, Deep Relaxation) in Siri, Spotlight and the Shortcuts
  app; a quick-start widget for the Home Screen and Lock Screen showing your streak and
  opening the practice you pick; a Lock Screen / Dynamic Island countdown while a session
  plays (Settings › "Countdown on Lock Screen"); and on iOS 18 a **Start Sleep** control for
  Control Center. Each opens that practice's setup with your last settings, one tap from
  starting; a session already playing is never interrupted. Links work too:
  `stillwave://start?mode=sleep`. The widgets read the streak from the app's App Group on
  the iPhone; nothing is sent anywhere.
* **Apple Watch breathing:** a small watch app (watchOS 10+) installed alongside the
  iPhone app. Pick one of the same four patterns (Relaxed, Sleep, Resonance, Box) and
  1–20 minutes; a ring swells and settles with each breath and the watch taps your wrist
  at every change, so you can follow it with the wrist down or eyes closed (it keeps
  running through a mindfulness session). It works on its own: no iPhone connection,
  account or network, and it's free.
* **Fair billing:** a plain "How billing works" note on the paywall, an optional on-device
  reminder 2 days before a free trial ends, the trial end date in Settings, one-tap
  "Manage or cancel subscription", Family Sharing on every plan, and a "Can't afford
  Premium?" page for requesting a free year.

Requirements: iPhone with **iOS 17 or later**, and a Mac with **Xcode 16 or later**.

---

## Install it on your iPhone with your existing Apple ID (free)

You don't need the paid Apple Developer Program. A free "Personal Team" works with any
Apple ID.

### 1. Prepare the Mac

1. Install **Xcode** from the Mac App Store (version 16 or newer) and open it once so it
   finishes installing its components.
2. Get this project onto the Mac. Either clone the repository, or download it from GitHub
   as a ZIP. You need the folder `ios/Stillwave`.

### 2. Add your Apple ID to Xcode

1. Open Xcode, then choose **Xcode › Settings… › Accounts**.
2. Click **+**, choose **Apple ID**, and sign in.
   A team named "*Your Name* (Personal Team)" appears.

### 3. Open and sign the project

1. Double-click `ios/Stillwave/Stillwave.xcodeproj`.
2. In the left sidebar click the blue **Stillwave** project icon, then select the
   **Stillwave** target, then the **Signing & Capabilities** tab.
3. Tick **Automatically manage signing**.
4. Set **Team** to *Your Name (Personal Team)*. Do the same for the **StillwaveWidgets**
   target (the widgets, Live Activity and Control Center control) and the
   **Stillwave Watch** target (the Apple Watch app; its identifier adds `.watchkitapp`).
5. Choose a unique identifier, for example `com.janedoe.stillwave`. Free accounts can't
   reuse an identifier that someone else has registered. Set it once: select the blue
   **Stillwave** project (not a target) › **Build Settings**, search for
   `STILLWAVE_BUNDLE_ID` and replace `com.yourname.stillwave`. The app uses it as is, the
   widgets add `.widgets`, and both share the App Group `group.<your identifier>`. If Xcode
   shows a red error, change the identifier again.

### 4. Prepare the iPhone

1. Connect the iPhone to the Mac with a cable, unlock it, and tap **Trust** when asked.
2. Turn on **Developer Mode**: on the iPhone go to **Settings › Privacy & Security ›
   Developer Mode**, switch it on, and restart when prompted. Confirm after the restart.
   (The option appears once the phone has been connected to Xcode. If you don't see it,
   select the phone in Xcode first, as in step 5.)

### 5. Build and run

1. At the top of the Xcode window, open the run-destination menu and choose your iPhone.
2. Press **⌘R** (or the ▶ button). The first build takes a minute.
3. The first launch fails with *"Untrusted Developer"*. On the iPhone open **Settings ›
   General › VPN & Device Management**, tap your Apple ID under *Developer App*, and tap
   **Trust**. Then launch Stillwave from the Home Screen.

### 6. Keeping it installed

* With a free Apple ID the app's signature **expires after 7 days**. When the app stops
  opening, connect the phone and press ⌘R again. Your settings and history are kept.
* Free accounts can have up to 3 sideloaded apps on a device at once.
* The paid Developer Program extends signing to a year, but it isn't required.
* After the first cable install you can enable **Window › Devices and Simulators › Connect
  via network** to rebuild over Wi-Fi.

### The natural guide voices

The recorded voices live in `Stillwave/Resources/Voices/` with an index in
`Stillwave/Resources/VoiceManifest.json`. If those files aren't there yet, render them once
on your Mac (about 20–40 minutes on Apple silicon, entirely offline after the first model
download, roughly 10 MB of audio):

```bash
brew install espeak-ng ffmpeg
cd ios/Stillwave
python3 -m venv .venv && source .venv/bin/activate
pip install "kokoro>=0.9.4" soundfile numpy
python -m spacy download en_core_web_sm
python3 tools/render_voice.py
```

Then build again in Xcode. Choose the voice in Stillwave › Settings › Guide voice. Any line
without a matching recording is read by the iPhone voice, so the app always works.

If you change a script, edit `tools/scripts_source.py`, run it, and re-run
`tools/render_voice.py`. Only the changed lines are re-rendered.

The sleep stories (`stories` in `Scripts.json`, line ids like `story.train.01`) haven't
been rendered with the neural voices yet, so for now they're read by the iPhone voice.
`tools/render_voice.py` includes them; run it to add Willow and Rowan recordings.

### Optional: better iPhone voices (free, offline)

If you choose "iPhone voice", Stillwave uses the best English voice installed on your
phone. For a more natural one, open **Settings › Accessibility › Spoken Content › Voices
› English**, then download an **Enhanced** or **Premium** voice.

### Troubleshooting

| Problem | Fix |
| --- | --- |
| "Failed to register bundle identifier" | Change the Bundle Identifier to something unique (step 3.5). |
| "Signing requires a development team" | Select your Personal Team (step 3.4). |
| iPhone is greyed out or "not supported" | Update Xcode, and make sure the phone runs iOS 17 or later. Unlock the phone and keep it connected while Xcode prepares it. |
| Xcode can't open the project | It needs Xcode 16+. Alternatively run `brew install xcodegen && cd ios/Stillwave && xcodegen generate`, which rebuilds the project from `project.yml`. |
| No sound | Turn up the volume. The app plays even when the ring/silent switch is set to silent. Check that Bluetooth headphones are connected. |
| Flashlight option missing | Your device has no torch (for example an iPad), or the iPhone is too warm. |

---

## Project layout

```
ios/Stillwave/
├── Stillwave.xcodeproj        Xcode project (folder-synchronised; new files are picked up automatically)
├── Info.plist                 Background audio + dark appearance
├── Stillwave.storekit         Local StoreKit products for testing purchases
├── project.yml                XcodeGen fallback
├── Shared/                    Compiled into the app and the widgets: links, App Group store,
│                              "Start …" App Intents, Live Activity attributes, Start Sleep control
├── StillwaveWidgets/          Widget extension: quick-start widget, Live Activity / Dynamic Island
├── StillwaveWidgets-Info.plist, StillwaveWidgets.entitlements
├── StillwaveWatch/            Apple Watch app: pattern and length, breathing ring, wrist taps,
│                              mindfulness runtime session (standalone, embedded in the iOS app)
├── StillwaveWatch-Info.plist  WKApplication, mindfulness background mode
└── Stillwave/
    ├── App/                   App entry point and object graph
    ├── Audio/                 SynthCore (tones/noise), MusicCore (generative music), SoundEngine,
    │                          GuideVoice (TTS), VoiceCatalog (bundled recordings)
    ├── Light/                 LightSafety (hard limits), TorchController
    ├── Safety/                Thermal/battery monitor, shake-to-stop
    ├── Session/               SessionController: clock, fades, cues, light, interruptions, lock screen
    ├── Store/                 StoreKit 2 purchases (Store) and the optional ad banner (AdSlot)
    ├── Models/                Modes, configuration, scripts and cue planner, evidence, history,
    │                          favorites (Favorites) and Pomodoro rounds (Pomodoro)
    ├── Resources/             Scripts.json (all guidance text), voice recordings + manifest
    └── Views/                 SwiftUI screens and components
tools/
├── scripts_source.py          Source of the guided scripts → Resources/Scripts.json
└── render_voice.py            Renders the scripts with Kokoro → Resources/Voices
```

### How the pieces fit together

* **SynthCore** renders audio in an `AVAudioSourceNode` on the real-time thread. It uses
  a phase-accurate binaural sine pair and xorshift white noise. Pink noise uses Paul
  Kellet's filter and brown noise a leaky integrator. All parameters are smoothed per
  sample, so changes and fades are click-free. The three noise colours are level-matched
  (≈ equal RMS).
* **SessionController** runs a single 10 Hz timer that keeps working with the screen
  locked, because the app holds a background `.playback` audio session. It drives the
  fade-in and fade-out, voice ducking, guided cues, bells, the torch, and the Now Playing
  info.
* **MusicCore** is a second real-time source: detuned wavetable pads moving through a
  random walk of six related chords, FM "kalimba" notes on a pentatonic scale, singing
  bowls with inharmonic partials, a drone and a pitch-swept frame drum. It feeds an
  `AVAudioUnitReverb` hall. Voices come from fixed pools, so nothing allocates on the
  audio thread.
* **CuePlanner** fits each script to the chosen duration, using the real length of each
  recording. The opening and closing keep a natural pace. The silences in the middle
  stretch for long sessions, up to a per-mode limit, after which you get open silence.
  Short sessions drop optional segments rather than rushing. Sleep guidance finishes
  before the fade, grows softer as it goes, and never wakes you.
* **LightSafety** holds every light limit as a compile-time constant: 0.2 Hz maximum
  modulation, 60% maximum depth, a slew-rate limit, a 50% brightness ceiling, a 30-minute
  maximum on-time, and a 15% battery cut-off. No setting can override them.

### Free with ads, or Premium

The app is free to use. Premium removes ads, unlocks the premium voices and keeps any
number of favorites (the free version keeps 3). Prices are set
in App Store Connect; the app shows whatever Apple returns.

| Product ID | Type | Price |
| --- | --- | --- |
| `stillwave.lifetime` | Non-consumable, Family Sharing on | $69.99 |
| `stillwave.premium.annual` | Auto-renewing, 1 year, 7-day free trial, Family Sharing on | $39.99 |
| `stillwave.premium.monthly` | Auto-renewing, 1 month, 7-day free trial, Family Sharing on | $7.99 |

Both subscriptions go in one subscription group called "Stillwave Premium". Give each a
7-day free introductory offer in App Store Connect. Apple allows one free trial per Apple ID
per group, and none on one-time purchases, so the paywall offers the trial on the
subscriptions and hides it once it has been used.

* **Family Sharing:** turn it on for all three products in App Store Connect (it is on in
  `Stillwave.storekit`). The paywall says "share with up to 5 family members".
* **Trial reminder:** when a purchase starts a free trial, the app asks for notification
  permission and schedules one local notification 2 days before
  the trial ends. It is removed if the trial is cancelled, expires or converts
  (`Store/TrialReminder.swift`).
* **Hardship access:** "Can't afford Premium?" on the paywall lets people email to ask for
  a free year. Set your address in `App/SupportContact.swift`, create a one-year free
  subscription offer code in App Store Connect, and reply with a code. People can redeem
  it from the same page.

* **Free tier and credits:** free sessions run up to 30 minutes, with every mode, sound
  and safety feature. Watching an optional rewarded video earns a credit (up to 30 a day,
  40 banked). 3 credits unlock one Premium session; 20 credits buy a 24-hour day pass
  (no ads, every voice, any length). New users start with 3 credits. Limits live in
  `Store/Rewards.swift`. Debug builds without the ad SDK show a 5-second test ad, and
  Settings has "Add 10 test credits".
* **Thank-you price:** after 30 reward videos, a free user gets a 72-hour offer of Premium
  Yearly at $24.99 (instead of $39.99) or Lifetime at $49.99 (instead of $69.99). It can
  come back at most once a month, after another 30 videos. The count stays on the device.
  Create the two extra products in App Store Connect: `stillwave.premium.annual.thanks`
  (auto-renewable, same "Stillwave Premium" group, $24.99/year, no trial) and
  `stillwave.lifetime.thanks` (non-consumable, $49.99). DEBUG builds have
  "Start thank-you offer" in Settings.
* **Testing purchases in Xcode:** the scheme uses `Stillwave.storekit`, so the paywall works
  in the simulator and on your phone with fake purchases. If the paywall shows no prices,
  open **Product › Scheme › Edit Scheme › Run › Options** and pick `Stillwave.storekit`
  under **StoreKit Configuration**.
* **Your own phone:** Debug builds have an **Owner unlock** switch under Settings ›
  Premium. It is compiled out of Release builds.
* **Ads:** the Google Mobile Ads package is linked and set up with Google's public **test**
  IDs, so test builds show "Test Ad" placeholders and earn nothing. To earn money, create
  an AdMob app with three ad units (banner, rewarded, interstitial) and put your IDs in
  the target's build settings `STILLWAVE_ADMOB_APP_ID`, `STILLWAVE_ADMOB_BANNER`,
  `STILLWAVE_ADMOB_REWARDED` and `STILLWAVE_ADMOB_INTERSTITIAL` (Release at least). Each
  kind turns off if its ID is empty. Where ads show: a banner on Home and the session
  summary, opt-in rewarded videos for credits, and a muted full-screen ad after at most
  one in three finished sessions (never after Sleep). Never during a session; always
  non-personalised. Before the public launch, update `legal/PRIVACY.md` (then run
  `tools/legal_source.py`) and the App Store privacy label for ads, add the full Google
  SKAdNetwork list to `Info.plist`, and add Google's consent form (UMP) for the EEA and UK.

### Privacy

Without ads, the app makes no network requests and asks for no permissions up front.
Notification permission is requested only when you start a free trial (for the reminder) or turn on the
daily reminder; alarm (or notification) permission only when you turn on Wake me gently;
and Apple Health access (write-only, Mindful Minutes) only when you turn on "Save to Apple
Health". Health data is never read or sent anywhere. Torch control doesn't need
camera access. Settings and your practice log are stored only in the app's local
`UserDefaults`.

### Disclaimer

Stillwave is a personal relaxation tool, not a medical device. It doesn't diagnose, treat
or prevent any condition.
