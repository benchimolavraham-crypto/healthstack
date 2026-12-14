# Stillwave: an offline meditation & sleep app for iPhone

Stillwave is a native SwiftUI + AVFoundation app for personal use. It's inspired by
light-and-sound meditation apps such as Lumenate, but it's built around what the evidence
supports (see [SCIENCE.md](SCIENCE.md)) and **it never strobes**.

![Stillwave screens: onboarding, practices, evidence, settings and a sleep session](screenshots.jpg)

* **Completely offline.** No accounts, subscriptions, ads, analytics, network code or
  third-party dependencies. All sound is synthesised live on the device, and all guidance
  is spoken by iOS's built-in text-to-speech.
* **Five practices:** Meditate, Sleep, Deep Relaxation, Stress Relief and Focus.
  Each can be **guided** (original scripts, spoken by an on-device voice) or **unguided**
  (silence, with optional interval bells).
* **Adjustable duration** (1–180 min), breathing pace, sound mix and fade-out length.
* **Generated audio:** binaural beats (carrier 120–400 Hz, beat 1–30 Hz) and white, pink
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
4. Set **Team** to *Your Name (Personal Team)*.
5. Change **Bundle Identifier** from `com.yourname.stillwave` to something unique, for
   example `com.janedoe.stillwave`. Free accounts can't reuse an identifier that someone
   else has registered. If Xcode shows a red error here, change the identifier again.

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

### Optional: better voices (free, offline)

The guide uses the best English voice installed on your phone. For a much more natural
voice, open **Settings › Accessibility › Spoken Content › Voices › English**, then
download an **Enhanced** or **Premium** voice. Pick it in Stillwave › Settings › Guide voice.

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
├── project.yml                XcodeGen fallback
└── Stillwave/
    ├── App/                   App entry point and object graph
    ├── Audio/                 SynthCore (real-time DSP), SoundEngine (AVAudioEngine), GuideVoice (TTS)
    ├── Light/                 LightSafety (hard limits), TorchController
    ├── Safety/                Thermal/battery monitor, shake-to-stop
    ├── Session/               SessionController: clock, fades, cues, light, interruptions, lock screen
    ├── Models/                Modes, configuration, scripts and cue planner, evidence, history
    └── Views/                 SwiftUI screens and components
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
* **CuePlanner** fits each script to the chosen duration. The opening plays first, body
  prompts are spread evenly with long silences, and the closing ends before the fade. For
  Sleep, the voice gets softer as the session goes on and never wakes you with a closing
  bell.
* **LightSafety** holds every light limit as a compile-time constant: 0.2 Hz maximum
  modulation, 60% maximum depth, a slew-rate limit, a 50% brightness ceiling, a 30-minute
  maximum on-time, and a 15% battery cut-off. No setting can override them.

### Privacy

The app makes no network requests and asks for no permissions. Torch control doesn't need
camera access. Settings and your practice log are stored only in the app's local
`UserDefaults`.

### Disclaimer

Stillwave is a personal relaxation tool, not a medical device. It doesn't diagnose, treat
or prevent any condition.
