# Logcat Report — App Crashes on Launch (2026-12-18)

## Summary

The installed app (`com.jagdish.todo.personal_todo`, version `2.0.0`, versionCode `5`) **crashes immediately on launch** on the Vivo T2x. It never reaches Flutter/Dart code.

The crash is a `ClassNotFoundException` for `com.jagdish.todo.personal_todo.MainActivity`. The installed APK does not contain that class. The root cause is in the Android Gradle config: after commit `e2f2442` downgraded AGP `9.1.0 → 8.13.0`, the Kotlin Android plugin is never applied to the `:app` module, so `MainActivity.kt` is not compiled into the APK.

**Status:** diagnosed only — the fix below has **not** been applied, built, or verified yet. That is the remaining work.

---

## Device & app under test

| Item | Value |
|---|---|
| Device | vivo V2253 (Vivo T2x), product `V2225C`, USB ID `2d95:6003` |
| Android | 15 (API 35) |
| Package | `com.jagdish.todo.personal_todo` |
| Version | `versionName=2.0.0`, `versionCode=5` (matches `pubspec.yaml`: `2.0.0+5`) |
| Installed path | `/data/app/~~KCY3i21izt9nR5MWyslGSg==/com.jagdish.todo.personal_todo-KoNuokMBmwQ24sbofdj_wA==/base.apk` |
| Repo HEAD at time of report | `43a63ea fix(startup): defer notification init/permission to post-frame and harden startup for Vivo/OEM devices` |

## Reproduction

```bash
adb logcat -c
adb shell am force-stop com.jagdish.todo.personal_todo
adb shell monkey -p com.jagdish.todo.personal_todo -c android.intent.category.LAUNCHER 1
sleep 5
adb shell pidof com.jagdish.todo.personal_todo || echo "(not running)"
adb logcat -d -v time | grep -E "FATAL EXCEPTION|ClassNotFoundException|personal_todo"
```

Result: the process is not running after ~5 s; `topResumedActivity` stays on `com.android.launcher3/.Launcher`.

## Crash from `adb logcat`

```
12-18 20:23:58.397 E/AndroidRuntime(16624): FATAL EXCEPTION: main
12-18 20:23:58.397 E/AndroidRuntime(16624): Process: com.jagdish.todo.personal_todo, PID: 16624
12-18 20:23:58.397 E/AndroidRuntime(16624): java.lang.RuntimeException: Unable to instantiate activity ComponentInfo{com.jagdish.todo.personal_todo/com.jagdish.todo.personal_todo.MainActivity}: java.lang.ClassNotFoundException: Didn't find class "com.jagdish.todo.personal_todo.MainActivity" on path: DexPathList[[zip file "/data/app/~~KCY3i21izt9nR5MWyslGSg==/com.jagdish.todo.personal_todo-KoNuokMBmwQ24sbofdj_wA==/base.apk"], ...]
12-18 20:23:58.397 E/AndroidRuntime(16624): 	at android.app.ActivityThread.performLaunchActivity(ActivityThread.java:4563)
12-18 20:23:58.397 E/AndroidRuntime(16624): 	at android.app.ActivityThread.handleLaunchActivity(ActivityThread.java:4871)
12-18 20:23:58.397 E/AndroidRuntime(16624): 	at android.app.servertransaction.LaunchActivityItem.execute(LaunchActivityItem.java:112)
12-18 20:23:58.397 E/AndroidRuntime(16624): 	at android.app.servertransaction.TransactionExecutor.executeNonLifecycleItem(TransactionExecutor.java:220)
12-18 20:23:58.397 E/AndroidRuntime(16624): 	at android.app.servertransaction.TransactionExecutor.executeTransactionItems(TransactionExecutor.java:148)
12-18 20:23:58.397 E/AndroidRuntime(16624): 	at android.app.ActivityThread$H.handleMessage(ActivityThread.java:3097)
12-18 20:23:58.397 E/AndroidRuntime(16624): 	at android.os.Handler.dispatchMessage(Handler.java:109)
12-18 20:23:58.397 E/AndroidRuntime(16624): 	at android.os.Looper.loopOnce(Looper.java:250)
12-18 20:23:58.397 E/AndroidRuntime(16624): 	at android.os.Looper.loop(Looper.java:340)
12-18 20:23:58.397 E/AndroidRuntime(16624): 	at android.app.ActivityThread.main(ActivityThread.java:9911)
12-18 20:23:58.397 E/AndroidRuntime(16624): 	at java.lang.reflect.Method.invoke(Native Method)
12-18 20:23:58.397 E/AndroidRuntime(16624): 	at com.android.internal.os.RuntimeInit$MethodAndArgsCaller.run(RuntimeInit.java:621)
12-18 20:23:58.397 E/AndroidRuntime(16624): 	at com.android.internal.os.ZygoteInit.main(ZygoteInit.java:957)
12-18 20:23:58.397 E/AndroidRuntime(16624): Caused by: java.lang.ClassNotFoundException: Didn't find class "com.jagdish.todo.personal_todo.MainActivity" on path: DexPathList[[zip file "/data/app/~~KCY3i21izt9nR5MWyslGSg==/com.jagdish.todo.personal_todo-KoNuokMBmwQ24sbofdj_wA==/base.apk"], ...]
12-18 20:23:58.397 E/AndroidRuntime(16624): 	at dalvik.system.BaseDexClassLoader.findClass(BaseDexClassLoader.java:279)
12-18 20:23:58.397 E/AndroidRuntime(16624): 	at java.lang.ClassLoader.loadClass(ClassLoader.java:644)
12-18 20:23:58.397 E/AndroidRuntime(16624): 	at java.lang.ClassLoader.loadClass(ClassLoader.java:580)
12-18 20:23:58.397 E/AndroidRuntime(16624): 	at android.app.AppComponentFactory.instantiateActivity(AppComponentFactory.java:95)
12-18 20:23:58.397 E/AndroidRuntime(16624): 	at android.app.Instrumentation.newActivity(Instrumentation.java:1448)
12-18 20:23:58.397 E/AndroidRuntime(16624): 	at android.app.ActivityThread.performLaunchActivity(ActivityThread.java:4544)
12-18 20:23:58.397 E/AndroidRuntime(16624): 	... 13 more
```

The same crash appears earlier in the buffer for the pre-update install (20:12:07–20:12:12, PIDs 13141/13471/13527) and again for the current install (20:23:58, PID 16624).

## APK inspection evidence

Pulled the installed APK (`adb pull`, 24,797,562 bytes) and inspected its dex files:

```
classes.dex      1,038,508 bytes   (contains io.flutter.* embedding strings)
classes2.dex       214,060 bytes
lib/arm64-v8a/libflutter.so   11,317,712 bytes
lib/arm64-v8a/libapp.so        6,947,760 bytes   (Dart AOT compiled fine)
```

* `strings classes*.dex | grep -iE "jagdish|MainActivity|personal_todo"` → **no** `com/jagdish/todo/personal_todo/MainActivity` descriptor (only an unrelated lowercase `mainActivity` string).
* `adb shell dumpsys package com.jagdish.todo.personal_todo` → manifest's launcher activity is `com.jagdish.todo.personal_todo/.MainActivity`, so Android tries to instantiate a class that is not in the APK.
* Repo source does contain the class: `android/app/src/main/kotlin/com/jagdish/todo/personal_todo/MainActivity.kt` (`package com.jagdish.todo.personal_todo`, `class MainActivity : FlutterActivity()`).

So the APK was built from this repo, but its Kotlin `MainActivity` was never compiled.

## Root cause

`android/app/build.gradle.kts` currently has:

```kotlin
plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}
```

* `android/settings.gradle.kts` declares `id("org.jetbrains.kotlin.android") version "2.4.0" apply false` — declared, but **never applied** by the app module.
* Commit `e2f2442` ("build(android): make Gradle config compatible with installed Flutter stable toolchain") changed AGP `9.1.0 → 8.13.0` in `android/settings.gradle.kts` and deleted the `kotlin { compilerOptions { jvmTarget = JVM_17 } }` block from `android/app/build.gradle.kts`.
* AGP 9.x has built-in Kotlin support; AGP 8.13 does not. With AGP 8.13 and no `kotlin-android` plugin, Gradle ignores `MainActivity.kt` during compilation, producing an APK without the class. Nothing warns loudly at build time.

## Proposed fix (NOT verified yet)

In `android/app/build.gradle.kts`:

```kotlin
plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}
```

If the build then reports an inconsistent JVM target (Java 17 in `compileOptions` vs. Kotlin's default `jvmTarget`), restore the removed block (or the Kotlin DSL equivalent compatible with the applied Kotlin plugin version):

```kotlin
kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}
```

Do **not** revert AGP back to 9.1.0 — the downgrade was made for compatibility with the installed Flutter stable toolchain.

## Verification checklist for the fixing agent

1. Apply the plugin fix.
2. Build from the repo root (Codespace instructions from `README.md`):
   ```bash
   export ANDROID_HOME=$HOME/Android/Sdk
   export PATH=$PATH:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools
   flutter pub get
   flutter build apk --release    # or --debug as documented in README
   ```
3. Confirm the built APK actually contains the class:
   ```bash
   unzip -p build/app/outputs/flutter-apk/app-release.apk 'classes*.dex' | strings | grep -F 'com/jagdish/todo/personal_todo/MainActivity'
   ```
   (Use `build/app/outputs/flutter-apk/app-debug.apk` for a debug build. If this grep fails, the plugin is still not compiling Kotlin — stop and fix that first.)
4. Install on a device/emulator and launch:
   ```bash
   adb install -r build/app/outputs/flutter-apk/app-release.apk
   adb logcat -c
   adb shell monkey -p com.jagdish.todo.personal_todo -c android.intent.category.LAUNCHER 1
   sleep 5
   adb shell pidof com.jagdish.todo.personal_todo
   adb logcat -d -v time | grep -E "FATAL EXCEPTION|AndroidRuntime|flutter|personal_todo" | tail -80
   ```
   Expected: PID is alive, no `FATAL EXCEPTION`, Flutter UI renders.
5. Smoke-test the features touched by recent commits (startup notification init/permission on Vivo/Android 15, task carry-forward on refresh, snoozed reminder scheduling).
6. Note: `android/app/build.gradle.kts` still signs `release` with the debug signing config (pre-existing setup).

## Handover / environment notes

* The diagnosing machine (jagdish's laptop) has `adb` installed at `~/.local/opt/platform-tools/` (symlinked at `~/.local/bin/adb`) and the Vivo T2x connected; it has **no Flutter, Java, JDK, or Gradle**, so the APK could not be built there.
* GitHub Codespaces has no USB-connected phone; the fixing agent should do the build and static APK verification in the Codespace, publish the APK (artifact/release or commit to a known path), and the user can `adb install -r` it on the laptop, or ask the agent to verify on an emulator.
* Raw logcat dumps from the diagnosis session exist only on the laptop at `/tmp/opencode/logcat-before.txt` and `/tmp/opencode/logcat-after.txt` (not committed).
* Repo push access confirmed for the account used on the laptop; branch is `main`.
