# jesterec

A menu-bar recorder for your Mac, in the jester sampler style (white, sage and pastel red, squircles, and a plain serif "jesterec" wordmark).

| mode | what it does | saves to |
|---|---|---|
| **audio** | Records what your Mac plays (everything, or one app), your mic, or both mixed together. Trims silence at both ends (a setting) and saves a WAV that's also copied to the clipboard | `~/Downloads/jesterAudio/Sample_001.wav` |
| **screen** | Records the whole screen, one window or an area you drag, with system audio and/or your mic | `~/Downloads/jesterVideo/Screen_001.mov` |
| **link** | Paste a YouTube or Instagram link and get WAV, MP3, MP4 or MOV | wav/mp3 → `~/Downloads/jesterAudio`, mp4/mov → `~/Downloads/jesterVideo` |

All audio goes to **jesterAudio** and all video to **jesterVideo**, both in Downloads. Change either in settings › save to.

**⌥⇧R** starts an audio recording and **⌥⇧Space** starts a screen recording, from anywhere, using your latest settings for that mode. Press either one again to stop.

---

## Build and run (about 5 minutes the first time)

1. Install **Xcode** from the Mac App Store (free, but a big download) and open it once so it finishes setting up.
2. Unzip `jesterec` and double-click **`jesterec.xcodeproj`**.
3. Press **⌘R**. Xcode builds the app and starts it. A waveform icon appears in your **menu bar** (there's no Dock icon). Click it.
4. The first time, macOS asks for **Screen & System Audio Recording** permission. Allow it, then quit jesterec (gear icon › **quit jesterec**, or the ■ button in Xcode) and press ⌘R again. macOS only applies this permission once the app restarts.
5. Using an input device or the mic asks for **Microphone** permission the first time.

### If Xcode shows errors

This project was written without a Mac to compile it on (the workspace runs Linux). Every file was checked with a real Swift parser, and every Apple API call was reviewed by hand, but **the first build may still show a few red errors.** Copy the error text (or take a screenshot of Xcode's issue list) and send it to me; they're usually one-line fixes.

### Permission keeps asking after every build?

The project uses "Sign to Run Locally", so you don't need an Apple developer account. The catch is that macOS may forget the screen-recording permission whenever you rebuild. To stop that:

1. Click the blue **jesterec** project at the top of Xcode's sidebar, then the **jesterec** target, then **Signing & Capabilities**.
2. Tick **Automatically manage signing**.
3. Choose your Apple ID under **Team** (click "Add Account…" if needed; a free Personal Team works).

### Keep it without Xcode

Every build (⌘B or ⌘R) copies the finished app into **/Applications** automatically (a post-build step in the shared `jesterec` scheme). So: press **⌘B**, quit Xcode, and open jesterec from Applications or Spotlight. If a copy in Applications is running when you build, it's quit first so it can be replaced; just open it again afterwards. To launch it at login, go to System Settings › General › Login Items and add jesterec.

---

## Using it

- **mode picker:** choose audio, screen or link.
- **source bar** (audio): the dropdown picks what *system audio* means: *everything* your Mac plays (except jesterec) or *only one app* (just Spotify, just Logic, and so on). The chips below turn **system audio** and the **mic** on or off, so you can record the Mac only, the mic only, or both mixed into one file (for example, a track in your headphones plus your voice). The small arrow next to mic picks the microphone, audio interface or loopback driver (like BlackHole). Use headphones when recording both, or the mic also picks up the speakers.
- **source bar** (screen): *whole screen* (pick a display), *one window*, or *drag an area when I press record*. The chips below it turn **system audio** and the **mic** on or off for each recording. The small arrow next to mic picks which microphone.
- **record** (the big pastel-red button) or **⌥⇧R** (audio) / **⌥⇧Space** (video). Screen recordings get a 3-second countdown, which you can change in settings.
- **after a recording:** drag the red handles to adjust the trim, press ▶ to hear exactly what will be saved, and use *reset trim* to go back to the automatic edges. With auto-save on (the default), the WAV is already saved and copied. Change the trim and the button becomes **save as new**.
- **clipboard or folder** (the small pill on the right of the audio tab, picked before you record): *clipboard* keeps recordings out of your folder. Each one is ready to ⌘V or drag, you can adjust the trim and press **copy again**, and **save** still keeps it in your folder if you want. *Folder* saves every recording to jesterAudio. Clipboard clips live in jesterec's own clip folder until you clear them in settings › clipboard clips (they go to the Trash), because a DAW may still be using a clip you dragged in. Videos are always saved to the folder, since video files are too big to juggle on the clipboard.
- **Drag before saving:** drag the result card (the ≡ handle, or anywhere on it) straight into Ableton, Logic, FL Studio or Finder. jesterec writes exactly the trimmed part as a WAV the moment the drag starts.
- **search recent files:** the box next to RECENT filters the list by file name, like "92bpm", "Am" or "Screen". The ☆ shows favourites only.
- **⌘V pastes the file** wherever files can be pasted: Finder, a project folder, Messages, Slack, email. Most DAWs (Logic, Ableton) want files dragged in rather than pasted.
- **recent:** play, ☆ favourite, copy again, show in Finder, or remove. Removing offers *remove* (from the list only) or *move to Trash*. Nothing is ever permanently deleted.
- **Drag into your DAW:** drag any recent item, or the saved-file card, straight into Logic, Ableton, FL Studio or Finder.
- **Search and favourites:** type in the search box to filter by name (for example "92bpm" or "Am"). The ☆ next to it shows favourites only.
- **BPM and key in names** (settings › audio files › *add BPM & key to names*, off by default): samples are named like `Sample_014_92bpm_Am.wav`, and the review card shows "92 BPM · A minor". BPM is only added for clips of 3 seconds or more, and the key only when the detection is confident, so a drum loop gets a BPM but no key.

### link mode

1. **One-time setup:** link mode uses two free, open-source tools, **yt-dlp** and **ffmpeg**. If you have Homebrew, click **install with Homebrew** in jesterec. If not, jesterec shows two commands to paste into Terminal (one installs Homebrew, one installs the tools).
2. Copy a share link from YouTube or Instagram and open jesterec. The link is already filled in from your clipboard (or press **paste**).
3. Pick **wav**, **mp3**, **mp4** or **mov**, and press the pastel-red ↓ button. Press it again to cancel.
4. The file is saved to `~/Downloads/jesterAudio` (wav, mp3) or `~/Downloads/jesterVideo` (mp4, mov) and copied to your clipboard.
   **Only need a bit?** Tap *whole video* to switch it to **only a part**, then type *from* and *to* (`0:42` → `0:58`, or `1:02:30`). Only that part is downloaded, and the file name says which part (`… 0m42s-0m58s.wav`). Video is cut exactly at those times. For audio, **trim it into a sample** opens it in the trim editor, where it becomes a `Sample_NNN.wav` like any recording.

- **Video quality:** 720p, 1080p (default), 4K or best. jesterec prefers H.264 + AAC so MP4 and MOV play everywhere, including QuickTime and Final Cut.
- **Signing in:** some Instagram posts and some YouTube videos only download when you're signed in. Pick the browser you're signed in with (the "not signed in" chip, or settings › link mode), and yt-dlp uses that browser's sign-in on your Mac. macOS may ask once for keychain access for Chrome-based browsers. Safari may need Full Disk Access for jesterec.
- **If a link suddenly stops working:** YouTube and Instagram change things often. Settings › link mode › **update** updates yt-dlp, which fixes most of these.
- Everything runs on your Mac: no website, no server, nothing uploaded. Links are passed to yt-dlp as plain data, so a pasted "link" can never run commands.
- YouTube's and Instagram's terms don't allow downloading most content. Use this for your own uploads and for material you're using creatively for yourself, and clear anything you sample before releasing it.

### Settings (gear icon)

**Hover over any setting** and a small tooltip pops up explaining what it does in plain English.

- save to: the audio folder and the video folder
- trimming: on/off, sensitivity (how quiet a sound can be and still count as sound), keep before the sound, keep after the sound
- audio files: 16/24-bit, 44.1/48 kHz, stereo/mono, auto-save, copy to clipboard, BPM & key in names, file names
- screen recording: 24/30/60 fps, full/half size, HEVC/H.264, .mov/.mp4, countdown, show pointer, highlight clicks, copy video to clipboard, file names
- link mode: MP3 quality, video quality, sign-in browser, copy to clipboard, and a yt-dlp version check with an update button
- shortcuts to the macOS permission panels

Every setting is remembered. Updating from an older version moves both folders to jesterAudio and jesterVideo once; after that, your choice sticks.

---

## How it works

- **Capture:** ScreenCaptureKit for system audio, single-app audio and screen recording (built-in movie writer, macOS 15+), and AVFoundation for input devices.
- **Trimming:** the same algorithm as jester sampler, which passed its tests in Chrome. It measures loudness in 10 ms windows and estimates the noise floor from the first and last 300 ms only. Nothing is trimmed unless the edges are at least 15 dB quieter than the music. A lone click doesn't count as the start, the end threshold is lower so reverb tails are kept, and pre/post-roll is added. The middle is never touched.
- **Files:** genuine PCM WAV (16/24-bit). 44.1 kHz is made by high-quality resampling from the 48 kHz capture. Names are sequential and checked against what's actually in the folder, so nothing is ever overwritten.
- **Clipboard:** the saved file itself goes on the clipboard, exactly like Finder's Copy. No helper is needed in a native app.
- **Crash safety:** audio is backed up to disk every half-second while recording. If jesterec or your Mac quits mid-take, the take is recovered the next time jesterec opens.
- **Heavy work** (trimming, resampling, encoding) runs off the main thread, so the UI never freezes.

## Limits

- **BPM and key are estimates.** In testing they were right on drum loops from 85 to 174 BPM, on major and minor progressions, and on a drums + chords + noise mix. Real music is messier, though. The most common slip is half or double time (drum & bass read as 87 instead of 174). The other is a minor key read as its relative major (A minor vs C major), which share the same notes, so the sample still fits.

- Screen recordings are written by macOS's own recorder; if the Mac crashes mid-recording, that video file may not be playable. Audio takes are always recoverable.
- macOS periodically re-confirms screen-recording permission for apps that use it. That's a system prompt, not jesterec.
- "Only one app" captures that app's audio while it has a window open.

## Project layout

```
jesterec/App       app entry, state (AppModel), settings
jesterec/Capture   audio sources, take recorder, screen recorder, area picker, countdown, ⌥⇧R / ⌥⇧Space hotkeys, link converter
jesterec/DSP       silence detection, WAV encoder, resampling
jesterec/Files     file naming, clipboard, recent list
jesterec/UI        design system, wordmark, views
tools/             project + wordmark generators
```

## App icon

The icon is a hand-drawn pixel art "j" in a macOS squircle. There are three versions:

- **crisp** (current): an upright, solid pixel j whose dot is a pastel-red sparkle, with more sparkles above.
- **star**: an italic, bit-crushed j with sparkles flying out.
- **hat**: the italic j wearing a jester's cap with bells.

To switch, run `bash tools/set_icon.sh star` (or `hat`, or `crisp`) in Terminal from the project folder, then rebuild. The menu-bar icon is a plain bold j with two sparkles (`tools/make_menubar_icon.py`), drawn as a template image so macOS tints it for light and dark menu bars.

## Look

- **Wordmark:** "jesterec" as one word, all lowercase, in Instrument Serif. No bit-crush.
- **Dropdowns** are jesterec's own squircle popovers. Rows turn pastel green when you hover. macOS's built-in menus always use your system accent colour (usually blue), so jesterec doesn't use them.

Fonts: Instrument Serif (SIL Open Font License, included).
