# RepTrack

A native iOS workout and progress tracker built with SwiftUI, SwiftData and Swift Charts. It runs fully offline: no account, no backend, no paid APIs.

## Install on your iPhone

**Requirements:** a Mac with **Xcode 16 or later** (free from the Mac App Store) and an iPhone running **iOS 17+**.

1. Open `RepTrack.xcodeproj` in Xcode.
2. Select the **RepTrack** target → **Signing & Capabilities**:
   - **Team:** choose your Apple ID (Xcode → Settings → Accounts → add it if needed). A free account works.
   - **Bundle Identifier:** change `com.personal.RepTrack` to something unique, e.g. `com.<yourname>.RepTrack`.
3. Connect your iPhone, select it as the run destination, and press **⌘R**.
4. First run on device: on the iPhone open **Settings → General → VPN & Device Management**, trust your developer certificate, and turn on **Developer Mode** (Settings → Privacy & Security) if asked.

> With a free Apple ID, apps installed from Xcode expire after 7 days. Your data stays on the phone, so just press ⌘R again to re-install. A paid developer account lasts a year.

### Run the tests

Press **⌘U** in Xcode (or `xcodebuild test -scheme RepTrack -destination 'platform=iOS Simulator,name=iPhone 16'`).

### If the project won't open

`RepTrack.xcodeproj` uses Xcode 16's folder-synchronised groups. If your Xcode version can't open it, regenerate it with XcodeGen:

```sh
brew install xcodegen
cd RepTrack && xcodegen generate
```

## Optional iCloud sync

The data model is already CloudKit-compatible. To turn sync on you need a **paid** Apple Developer account:

1. Target → **Signing & Capabilities** → **+ Capability** → **iCloud** → tick **CloudKit** and add a container (e.g. `iCloud.com.<yourname>.RepTrack`).
2. Add **Background Modes** → **Remote notifications**.
3. In the app: **Profile → iCloud Sync** on, then restart the app.

Without these steps the toggle has no effect and data stays on the device.

## Features

| Area | What's there |
|---|---|
| **Home** | Today's planned workout, Start/Resume, weekly calendar (done / scheduled / missed / rest), week streak, workouts vs. target, weekly volume vs. last week, working sets, muscles trained, recent PRs, last workout, next scheduled workout. |
| **Workout** | Create, edit, delete, duplicate and reorder routines. Split templates (Push/Pull/Legs, Upper/Lower, Full Body, Bro Split). Per exercise: sets, rep range, target weight, rest, order, notes. **Repeat Last Workout.** |
| **Active workout** | Previous date and per-set previous performance. Sets are pre-filled from last time, with ± weight/reps steppers and tap-to-type. Add/remove sets; warm-up, working and drop sets. Bodyweight, assisted and timed exercises. Optional RPE/RIR. Add, replace, skip, remove and reorder exercises. Pause/resume, finish, discard with confirmation. **Every change is saved immediately**, and an unfinished workout comes back after a crash or restart. |
| **Progression engine** | Rule-based suggestions with a plain-language reason. Never applied unless you tap **Apply**. Configurable increments per equipment type or per exercise. Plateau detection. |
| **Personal records** | Heaviest weight, most reps at a weight, estimated 1RM, exercise volume, most reps, longest hold, least assistance, longest week streak. Live trophy and haptic during a workout, plus a summary at the end. |
| **Progress** | Charts for exercise progress (top set, est. 1RM, volume), weekly volume, workouts per week, monthly consistency, muscle distribution, PR history and body weight. Date filters: 7D, 30D, 90D, 6M, 1Y, all time and custom. |
| **Compare** | Any two weeks, side by side: weight, reps, volume, est. 1RM, workouts, working sets, time, muscles and PRs. Green for up, orange for down, and no misleading percentages when data is missing. |
| **Muscle map** | Original front and back vector body drawn in SwiftUI. Intensity shows working sets per muscle; tap a muscle for its exercises and weekly/4-week set counts. |
| **History** | Browse by day, week or month, by exercise or by muscle, and by date range. Search. Full detail, edit, duplicate, repeat or delete. PRs and analytics are recalculated automatically. |
| **Rest timer** | Starts automatically after a set (configurable). Presets of 30/60/90/120/180 s, pause, ±15 s and skip. Based on timestamps, so it stays accurate in the background and survives a relaunch. Haptic when done, plus an optional local notification. |
| **Body** | Optional body weight and target, body fat, and chest/arm/waist/leg measurements with charts. Progress photos are stored only inside the app with iOS file protection, with an optional Face ID lock. |
| **Profile** | Units (lbs/kg, with conversion of all existing data), weekly target, first day of the week, weekly schedule, exercise library and custom exercises, increments, rest timer, haptics, CSV export. |

## How the numbers work

- **Volume:** Σ weight × reps over completed working and drop sets of *weighted* exercises. Warm-ups, bodyweight, assisted and timed sets are excluded rather than misreported.
- **Estimated 1RM:** Epley, `w × (1 + reps/30)`, only for weighted sets of 1–12 reps. Always labelled as an estimate.
- **Week streak:** consecutive weeks hitting your weekly workout target. The current week never breaks the streak while it's still in progress.
- **Muscle sets:** 1 per working set for the primary muscle, 0.5 for each secondary muscle. This describes training done; it does not measure recovery or growth.
- **PRs** are derived from your full history every time, so editing or deleting a workout recalculates them. Your first session of an exercise is the baseline.

### Progression rules (in order)

1. No history → log a baseline.
2. You reported pain or discomfort → go lighter, never heavier.
3. You rated it "very hard" or average RPE ≥ 9.5 → keep the same load.
4. Every working set at the top of your rep range → add one increment and aim for the lower part of the range.
5. Any set below the range two sessions in a row → step back one increment. Once → keep the load.
6. Otherwise → keep the load and add a rep.
7. Best est. 1RM over the last 3 sessions not above the earlier best → plateau note (recovery, technique, rest, volume).

Recommendations are optional training guidance, not medical advice.

## Project layout

```
RepTrack/
  App/            App entry, tab root, AppState (navigation + active workout)
  Models/         SwiftData models and enums (CloudKit-compatible)
  Services/       StrengthMath, ProgressionEngine, PersonalRecords, TrainingStats,
                  RestTimer, ExerciseLibrary (seed data + split templates),
                  notifications, haptics, photo store, unit conversion, CSV export
  ViewModels/     ActiveWorkoutViewModel
  Views/          Home, Workout, Progress, History, Profile, Common components
RepTrackTests/    XCTest: math, progression, PRs, stats, timer, SwiftData integration
```

Analytics logic works on plain value types (`ExercisePerformance`, `PerformedSet`), so it's unit-tested without a database. The integration tests use an in-memory SwiftData store.
