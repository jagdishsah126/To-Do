# On-device Test Report — v2.0.2 release (2026-12-18)

Handover evidence for the Codespace agent. Testing was done over USB debugging (`adb`) on a physical Vivo T2x.

## Build tested

| Item | Value |
|---|---|
| Artifact | GitHub release `v2.0.2-release` asset `personal-todo-release-v2.0.2.apk` (24,929,568 bytes) |
| Install command | `adb install -r /tmp/opencode/v202/personal-todo-release-v2.0.2.apk` → `Success` |
| Device | vivo V2253 (Vivo T2x), Android 15 (API 35) |
| Package | `com.jagdish.todo.personal_todo` |
| APK-reported version | `versionName=2.0.1`, `versionCode=6` ⚠️ (see "Version metadata" below) |
| Repo `main` during test | `79a34d0` |

## Results

| Test | Result | Notes |
|---|---|---|
| App install over existing build | PASS | `adb install -r` succeeded (same debug signing key) |
| Launch after install | PASS | `Displayed com.jagdish.todo.personal_todo/.MainActivity: +1s180ms`; process alive; no crash. Previous `ClassNotFoundException` is fixed. |
| Today tab | PASS | Shows BS date `2083 Poush 03`, backup banner, task list (`test1`, `test2` pre-existing), Add Task FAB |
| Upcoming tab | PASS | Shows empty state "No upcoming tasks." |
| Calendar tab | PASS | Shows Poush 2083 month grid, day selection, "No tasks on this day." |
| Stats tab | PASS | Streaks + Today / Last 7 days / This month stats render |
| Settings tab | PASS | General, Appearance, Task defaults, Notifications, Categories & Tags, Data export all scroll/render |
| New Task form + save | PASS | Created "ADB test task" (today, 9:06 PM, Normal); appeared under TODAY with countdown |
| Task reminder notification | PASS | Fired at 9:06 PM: `NotificationRecord pkg=com.jagdish.todo.personal_todo channel=task_reminders_lockscreen`, title `ADB test task`, actions Complete / Snooze / Skip. Verified via `adb shell dumpsys notification --noredact` |
| Complete action | PASS | Task moved to COMPLETED section |
| Quick add | PASS | Created "Quick test" at 9:11 PM via bolt dialog |
| Snooze (5 min) | PASS | Task rescheduled 9:11 → 9:14 PM, labeled `snoozed`; alarm scheduled in `dumpsys alarm` for ~21:14:44 |
| Filter & sort sheet | PASS | Opened; Status / Priority / Category / Recurring filters and Sort all render |
| Delete task | PASS | Deleted both tasks created during testing; original `test1`/`test2` untouched |
| **Search button** | **FAIL** | Tap does nothing; Dart exception (see below) |

No other Flutter/Android exceptions appeared in logcat during the session (only the 4 Search taps below).

## Bug found — Search button does nothing

Tapping the magnifier icon on Today raises:

```
I/flutter: Uncaught zone error: Null check operator used on a null value
I/flutter: #0      Navigator.of (package:flutter/src/widgets/navigator.dart:2937)
I/flutter: #1      Navigator.push (package:flutter/src/widgets/navigator.dart:2310)
I/flutter: #2      _TodoAppState._openSearch (package:personal_todo/app.dart:52)
I/flutter: #3      _InkResponseState.handleTap (package:flutter/src/material/ink_well.dart:1224)
...
```

The exception is swallowed by the framework so the app keeps running, but the search page never opens. Reproduced 4 times at 21:07:07, 21:07:34, 21:07:53, 21:08:20. Full excerpt: [`logcat-evidence.txt`](./logcat-evidence.txt).

**Root cause:** `_TodoAppState._openSearch()` called `Navigator.push(context, …)` with the State's `context`, which is the context of `TodoApp` — above the `MaterialApp` (and therefore above its `Navigator`). `Navigator.of()` found no navigator and threw on the null check.

**Fix applied on `main` (in the same handover commit):** `lib/app.dart` now owns a `GlobalKey<NavigatorState> _navigatorKey`, passes it to `MaterialApp(navigatorKey: …)`, and `_openSearch()` pushes through `_navigatorKey.currentState`. The laptop has no Flutter/Dart SDK, so this edit is **not compiled or re-tested yet** — the Codespace agent should run `flutter analyze`, rebuild, and re-run the Search test.

## Version metadata mismatch

The `v2.0.2` release APK reports `versionName=2.0.1`, `versionCode=6` because `pubspec.yaml` was still `version: 2.0.1+6` when that release was built. `pubspec.yaml` is now bumped to `2.0.3+7` on `main` so the next build (`flutter build apk --release` / `--debug`) reports the new version.

## Remaining verification for the Codespace agent

1. `flutter pub get && flutter analyze`
2. Build release APK; confirm the built APK reports `versionName=2.0.3`, `versionCode=7` (`adb shell dumpsys package com.jagdish.todo.personal_todo | grep -E "versionName|versionCode"`).
3. Re-test Search on device: tap magnifier → Search page opens with "Search tasks, tags, notes..." field, typing filters results.
4. Publish the new APK as a GitHub release and re-run the smoke tests above if desired.
5. Optional: verify quick-add/delete/backup/notification actions on the rebuilt APK (only reminder, complete, snooze, quick add, filter, delete were exercised here).

## Evidence files

Screenshots in [`screenshots/`](./screenshots/):

| File | Shows |
|---|---|
| `01-today-launch.png` | Today tab after launch (v2.0.2 build) |
| `02-calendar.png` | Calendar tab — Poush 2083 |
| `03-stats.png` | Stats tab — streaks + completion stats |
| `04-settings-top.png` | Settings tab — general/appearance |
| `05-new-task-form.png` | New Task form |
| `06-settings-defaults-notifications.png` | Settings — task defaults + notification options |
| `07-task-action-sheet.png` | Task action sheet (Complete/Snooze/Snooze until…/Skip/Reschedule/Edit/Archive/Delete) |
| `08-search-tap-no-response.png` | State after tapping Search (unchanged — bug) |

- `logcat-evidence.txt` — filtered logcat excerpt: launch success lines, then the four `_openSearch` exceptions.

## Test method (reproducible via adb)

```bash
# Keep screen awake while USB-connected (re-enabled for testing)
adb shell svc power stayon usb
adb install -r personal-todo-release-v2.0.2.apk
adb logcat -c
adb shell monkey -p com.jagdish.todo.personal_todo -c android.intent.category.LAUNCHER 1
adb shell uiautomator dump /sdcard/ui.xml && adb shell cat /sdcard/ui.xml  # inspect UI
adb exec-out screencap -p > screen.png                                      # screenshots
adb shell input tap <x> <y>                                                 # tap buttons
adb shell input text "ADB%stest%stask"                                      # type (space = %s)
adb logcat -d -v time | grep -E "E/flutter|FATAL EXCEPTION|I/flutter"
adb shell dumpsys notification --noredact | grep -A20 personal_todo
adb shell dumpsys alarm | grep personal_todo
adb shell svc power stayon false
```

Device state after testing: the test tasks created (`ADB test task`, `Quick test`) were deleted; original `test1`/`test2` remain. `svc power stayon` was reset to `false`. Test data from earlier versions is still on the device (only v2.0.1+6 → v2.0.2 update install was performed; no uninstall, no data wipe).
