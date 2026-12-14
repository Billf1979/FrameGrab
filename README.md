# FrameGrab â€“ export photos from iPhone videos

A native SwiftUI iPhone app (iOS 17+).

## What it does

**Every tab shows the video's info:** frame rate (e.g. `29.97 fps`, `60 fps`), resolution, duration, total frames, codec, and HDR.

| Tab | What it does |
|---|---|
| **Frames** | Scrub frame by frame (slider, Â±1, Â±10, hold to repeat, play/pause). Tap **Select This Frame** to add the frame you're on. Selected frames appear as a thumbnail strip: tap one to jump to it, tap Ã— to remove it. Then **Export N Photos**. |
| **Range** | Set **Start** and **End** with sliders or **Set to Current**. Choose **photos per second** (stepper, or the 1 / 2 / 5 / 10 / 15 / 24 / 30 / All buttons). It shows how many photos will be exported. Then batch export. |
| **Quality** | Defaults to **Original (match video)**: full video resolution at maximum quality. You can switch to High, Medium, Low or Custom (resolution 100/75/50/25% plus a quality slider). Format: HEIC (default), JPEG or PNG (lossless). Save to **Photos** or **Files**. Your choices are remembered. |

### How "same quality as the video" works
- The video is imported with `preferredItemEncoding: .current`, so iOS hands over the **original file** and doesn't re-encode it.
- Frames are pulled with zero time tolerance, so you get the exact frame you picked and not the nearest keyframe. They come out at the video's native pixel size, with maximum-quality encoding.
- HDR (Dolby Vision) videos are converted to standard dynamic range, like a screenshot. That's normal for still frames.

## Installing it without a Mac (free Apple ID + Windows PC)

GitHub's cloud Macs build the app. Sideloadly on Windows installs it on your iPhone, signed with your Apple ID.

### One-time setup
1. Make a free account at github.com.
2. Create a new repository called `FrameGrab`. Choose **Public** for unlimited free builds. Private works too, with about 40 builds a month free.
3. Push this folder to it. The workflow in `.github/workflows/build.yml` runs automatically.
4. Install **iTunes for Windows** from apple.com, not the Microsoft Store. Sideloadly needs its iPhone drivers.
5. Install **Sideloadly** from sideloadly.io.

### If GitHub won't build it (Codemagic)
GitHub sometimes won't give an account any Mac machines: builds then sit in the queue and fail with
"The job was not acquired by Runner". In that case, build on Codemagic instead, which has its own Macs:
1. Go to codemagic.io and sign up with **GitHub**.
2. Click **Add application**, choose GitHub, and pick **FrameGrab**. It finds `codemagic.yaml` in the repository.
3. Click **Start new build**, choose the **FrameGrab unsigned IPA** workflow, and start it.
4. When it's green, download **FrameGrab.ipa** from the build's **Artifacts**. Every later push to `main` builds automatically.

### Each time you install or renew it
1. On GitHub, open **Actions â€º Build iPhone app** and click the latest green run.
   (No run yet? Click **Run workflow**.) Under **Artifacts** at the bottom, download **FrameGrab-ipa** and unzip it to get `FrameGrab.ipa`.
2. Plug your iPhone into the PC with a cable. Unlock it and tap **Trust** if asked.
3. Open Sideloadly, drag `FrameGrab.ipa` in, type your Apple ID email, and click **Start**. Then enter your Apple ID password and the 2-factor code when asked.
4. First time only, on the iPhone:
   - Turn on **Settings â€º Privacy & Security â€º Developer Mode**. The phone restarts.
   - Go to **Settings â€º General â€º VPN & Device Management**, tap your Apple ID, then tap **Trust**.
5. Open FrameGrab.

**Free Apple ID limits:** the app stops opening after **7 days**. Re-run step 3 to renew it; your settings are kept. You can have at most 3 sideloaded apps at once. The $99/yr Apple Developer Program removes the 7-day limit.

## Building it on a Mac (if you ever have one)

Apple only allows iPhone apps to be built with **Xcode, which runs only on macOS**. You can't build this on Windows. Options: your own Mac, borrowing one, or renting a cloud Mac (for example MacinCloud).

### Option A â€“ Xcode only (simplest)
1. In Xcode: **File â€º New â€º Project â€º iOS App**. Name it `FrameGrab`, Interface **SwiftUI**, Language **Swift**.
2. Delete the generated `ContentView.swift` and `FrameGrabApp.swift`.
3. Drag the `FrameGrab/` folder from this project (Models, Services, Views and FrameGrabApp.swift) into the project navigator. Choose "Copy items if needed".
4. Target â€º **General**: set Minimum Deployments to **iOS 17.0**.
5. Target â€º **Info**: add the key **Privacy â€“ Photo Library Additions Usage Description** with the value `FrameGrab saves the frames you export to your photo library.`
6. Target â€º **Build Settings**: search "Default Actor Isolation" and set it to **nonisolated**. This setting only exists in Xcode 26+. Without it, exporting runs on the main thread.
7. Target â€º **Signing & Capabilities**: pick your Apple ID team.
8. Plug in your iPhone, select it as the run destination, and press â–¶ï¸Ž.
   On the phone, turn on **Settings â€º Privacy & Security â€º Developer Mode** and trust your developer certificate (**Settings â€º General â€º VPN & Device Management**).

### Option B â€“ XcodeGen
```
brew install xcodegen
cd <this folder>
xcodegen
open FrameGrab.xcodeproj
```
Then do step 7 and step 8 above.

### Free vs paid Apple account
- **Free Apple ID:** works, but the app expires after 7 days. Press â–¶ï¸Ž again to reinstall it.
- **Apple Developer Program ($99/yr):** the app lasts a year, and you can install it via TestFlight without a cable.

## Files
```
FrameGrab/
  FrameGrabApp.swift          app entry
  Models/VideoInfo.swift      fps, resolution, codec, HDR, frameâ†”time math
  Models/ExportSettings.swift quality presets, format, destination (saved between launches)
  Models/VideoStore.swift     app state: loading, frame-accurate seeking, selection, range, export
  Services/FrameExporter.swift frame extraction, HEIC/JPEG/PNG encoding, save to Photos/Files
  Views/â€¦                     the three tabs + shared UI
```
