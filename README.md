# GaitTwin-Zero

![GaitTwin-Zero concept](docs/concept.svg)

**GaitTwin-Zero** is a small proof of concept. It is a Flutter app that takes a short walking video from an ordinary smartphone and estimates basic walking-timing indicators **entirely on the phone, with no internet**.

It was made with lower-limb prosthesis users in resource-constrained rehabilitation settings in mind, where a gait lab is often not available but a phone is.

> **Research prototype, not a medical device.** It does not diagnose or give clinical advice, and its results are not clinically validated.

## What it does

- Record or import a short walking video, filmed side-on.
- Detect leg landmarks on the phone with [MediaPipe Pose Landmarker](https://ai.google.dev/edge/mediapipe/solutions/vision/pose_landmarker).
- Find heel strikes, then calculate **cadence**, **step time** and **stride time**.
- Check data quality (visibility, occlusion, lighting, clip length). If the data is not good enough, the result is shown as *unavailable* instead of a guess.
- Save sessions on the phone, export one as JSON, or delete it.

## Run it

Requires Flutter 3.50+ and an Android phone running Android 9 or newer.

```bash
flutter pub get
flutter run --release
flutter test
```

## Privacy

Everything runs on the device. The release build has **no internet permission**, videos are deleted after analysis by default, and a session is exported only when you tap Export.

## Limitations

- 2D video only: no depth and no joint angles. Results depend on camera position.
- The far leg can be hidden, which can confuse left and right.
- Tested only on synthetic walking data so far, not yet on real users.

## Status

Working Android prototype. iOS is not implemented yet.
