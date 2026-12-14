# jesterec

A small menu-bar recorder for the Mac, made for sampling.

## What it does

- **audio:** record what your Mac plays (everything, or one app like Spotify), your mic, or both. Silence at the start and end is trimmed automatically. Keep it on the clipboard or save it as a WAV, and drag it straight into your DAW.
- **screen:** record the whole screen, one window or an area you drag, with system audio and/or your mic.
- **link:** paste a YouTube or Instagram link and get WAV, MP3, MP4 or MOV, either the whole thing or just a part.

**Shortcuts:** **⌥⇧R** records audio and **⌥⇧Space** records the screen, from any app. Press either again to stop.

Files go to **Downloads › jesterAudio** and **Downloads › jesterVideo**. You can change both in settings, and hovering over any setting explains what it does.

## Install

You need a Mac on **macOS 15 or newer** and a free Apple ID. It costs nothing.

1. **Get Xcode** from the Mac App Store (free, about 10 GB). Open it once and let it finish installing.
2. **Download this project:** click **Code › Download ZIP** above, then unzip it.
3. **Open `jesterec.xcodeproj`.**
4. **Set up signing (one time):** click the blue **jesterec** at the top of the left sidebar, then **Signing & Capabilities**.
   - Tick **Automatically manage signing**.
   - **Team:** pick your name, or choose **Add an Account…** and sign in with your Apple ID.
   - **Bundle Identifier:** change it to something of your own, like `com.yourname.jesterec`.
5. **Build:** press **⌘B**. If macOS asks for your keychain password, type your Mac login password and click **Always Allow**.
   jesterec is copied into your **Applications** folder automatically, so you can now **quit Xcode**.
6. **Open jesterec** from Applications. Look for the **j** in the menu bar at the top right of your screen.
7. **Allow recording:** press record. When macOS asks, open System Settings and turn **jesterec** on under **Screen & System Audio Recording**. Then quit jesterec (gear › quit jesterec) and open it again.

**Optional:**
- **Start it with your Mac:** System Settings › General › Login Items › **+** › jesterec.
- **Link mode** needs two free tools, yt-dlp and ffmpeg. jesterec offers to install them the first time you use it.

## Update

Download the new version and do steps 3–6 again. Your settings and recordings stay.

## If something's off

- **"needs Screen & System Audio Recording permission" won't go away:** go to System Settings › Privacy & Security › Screen & System Audio Recording, remove jesterec with **–**, then press record again and allow it. If that doesn't work, run this in Terminal with your bundle identifier, then try again:
  `tccutil reset ScreenCapture com.yourname.jesterec`
- **Can't see the j in the menu bar:** on MacBooks with a notch, icons can hide behind it. Quit a few menu-bar apps, or hold **⌘** and drag icons to make room.
- **A link stops working:** settings › link mode › **update**. YouTube and Instagram change often.
- **Xcode shows red errors:** use the latest Xcode, then **Product › Clean Build Folder** and build again.

## Note

Link mode is for your own uploads and for material you use creatively and privately. Respect creators' rights, and clear samples before you release anything.

Font: Instrument Serif (SIL Open Font License, included).
