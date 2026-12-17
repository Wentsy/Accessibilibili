# iOS CC subtitle speech test

This is opt-in and off by default. The switch is in the video detail page:
**更多選項 → 字幕朗讀**, between **保存到相簿** and **查看快取**. The item
includes the current state. The setting is remembered. Turning it on does not
turn on visual subtitles; when no visual track is selected, speech uses the first
available Bilibili caption track. This test does not use OCR or audio transcription.

## Regression checks

- Open an online video with verified Bilibili CC, leave visual subtitles off,
  and turn speech on through **更多選項**. The line should be read at its cue,
  and repeated playback-position updates must not produce repeated speech.
- Pause mid-line, resume, scrub ahead across several cues, then seek backward.
  Old speech must stop; seek must not queue skipped lines. Try 1.5× playback
  and a buffering interruption as well.
- Change the visual subtitle language, then switch to another part or video.
  Confirm the old language/part stops and no old captions leak through.
- With iPhone VoiceOver on, navigate through controls while a cue is playing.
  Focus must not move because of captions; changing accessibility focus should
  interrupt the caption rather than compete with navigation speech. Check audio
  overlap and intelligibility with VoiceOver and the video's own audio.
- Find the single **字幕朗讀** row with VoiceOver. The default double-tap
  still toggles. With Actions active, swipe up or down to **調整語速**,
  then double-tap to open the rate dialog. For touch, long-press the same row.
- The slider should announce its percentage and respond to VoiceOver's
  adjustable gestures. Compare the same CC line at 100% and 190%.
  Verify that Cancel discards the change, Done saves it across relaunch,
  and video speed stays unchanged.
- Test a video with no CC track, a video with only text burned into the picture,
  and downloaded video. None requires screen capture. Turn speech off while a
  cue is playing and confirm it stops. Reopen the app and check the saved state.

Run `flutter test test/player/cc_speech_timeline_test.dart` in the project Flutter
environment for parser and timeline cases. iOS VoiceOver, audio behavior, and
the in-app menu should also be checked on a physical device.
