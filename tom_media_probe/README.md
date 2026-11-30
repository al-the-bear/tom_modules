# tom_media_probe

The feasibility probe of the audio and video libraries planned for
`tom_modules` (webwork quest, todo group `audiovideo`): recording audio and
video, transcripts, audio analysis, and audio and frame extraction from
video, on macOS, Windows, Linux, iOS, Android and the web. The research and
the figures are in the webwork quest's `audiovideo_research.webwork.md`.

A probe, not a product: `publish_to: none`, and `buildkit_skip.yaml` keeps it
out of buildkit's scans and the workspace checks. BSD-3 like the modules.

## What it is

One screen per capability, opened from the menu, and an automated run per
capability that measures and writes a report.

| Capability | Screen | Automated run |
| --- | --- | --- |
| Recording | `lib/src/recording_screen.dart`: audio with device and format choice and a live level meter; video with camera choice and a preview | `lib/src/auto_run.dart`, started with `--dart-define=PROBE_AUTO=recording` |
| Extraction | `lib/src/extraction_screen.dart`: the sound and still frames out of a fixture, of the video recorded last, or of a file named by its path | `lib/src/extraction_auto_run.dart`, started with `--dart-define=PROBE_AUTO=extraction` |
| Transcript | `lib/src/transcript_screen.dart`: what is said in a speech fixture, in the sound or video recorded last, or in a file named by its path (a video's sound is extracted first); text, SRT and WebVTT | `lib/src/transcript_auto_run.dart`, started with `--dart-define=PROBE_AUTO=transcript` |

### Recording: the candidates

| Platform | Audio | Video |
| --- | --- | --- |
| macOS | `record` | `camera_desktop` behind `camera`'s API, and `camera_macos` with its own API |
| iOS, Android, web | `record` | `camera` |
| Windows | `record` | `camera_desktop`; `camera_windows` by swapping the dependency (the two cannot be in one build: both register as `camera`'s Windows implementation) |
| Linux | `record` (starts `parecord` and `ffmpeg`) | `camera_desktop` (GStreamer) |

### Extraction: the plugin

No permissive package extracts sound and frames on all six platforms, so
the probe carries its own plugin, [extract/](extract/README.md)
(`tom_media_extract_probe`), over each platform's demuxers and decoders:
AVFoundation, `MediaExtractor` / `MediaCodec` / `MediaMetadataRetriever`,
the Media Foundation Source Reader, the system's GStreamer on Linux, and in
the browser Web Audio and a `<video>` drawn to a canvas.

The fixtures are in [assets/fixtures/](assets/fixtures/README.md); every
frame carries its own number, so a frame got back says which frame it is.

### Transcript: the engines

- **sherpa-onnx** (`sherpa_onnx`, Apache-2.0) with Whisper tiny, base and
  small (MIT) and Parakeet TDT 0.6b v3 (CC-BY-4.0), the Silero voice
  activity detector cutting long sound into stretches
  (`lib/src/speech_engine.dart`). The transcript's shape and its exports
  are `lib/src/transcript.dart`, the word error rate too.
- **The platform's own recognizer over a file**, in the plugin's
  `transcribe` call: Apple's Speech framework (macOS, iOS) and Android's
  `SpeechRecognizer` with a file as its source (Android 13).

The models are not bundled. `tool/fetch_speech_models.sh <folder>` downloads
them (2.6 GB unpacked). The probe finds them in `PROBE_MODELS` (a folder;
default `models/` in the application's support folder) or downloads a
missing file from `PROBE_MODEL_URL` (`tool/serve_models.py <folder>` serves
one; the Android emulator reaches the host as `10.0.2.2`). In the browser
the files are fetched from `PROBE_MODELS` as a URL (default
`http://localhost:8765`) into the engine's in-memory file system.

The speech fixtures are in [assets/speech/](assets/speech/README.md), with
their reference texts, written by `tool/make_speech_fixtures.py` from
FLEURS (CC-BY-4.0).

## The automated recording run

It asks for the microphone, lists the input devices and the formats the
platform offers, records every format for `PROBE_SECONDS` (start and stop
latency, file size, level events), reads a raw PCM stream, records from a
second microphone if there is one, then records video from up to two cameras
with a preview on screen, and on macOS once more with `camera_macos`.

| `--dart-define` | Meaning |
| --- | --- |
| `PROBE_AUTO=recording` | start the run instead of the menu |
| `PROBE_SECONDS=10` | seconds per format |
| `PROBE_SKIP=audio,video,camera_macos` | parts to leave out |
| `PROBE_LONG_SECONDS=3600` | add one long recording |
| `PROBE_LONG_KIND=audio` | what the long recording records: `audio` or `video` |
| `PROBE_KEEP=true` | keep the recorded files |
| `PROBE_EXIT=true` | end the application when the run is over (desktop) |

The report is printed as `PROBE_PART <n> <json part>` lines (Android's log
cuts long lines) and written as `recording_report.json` into the
application's temporary folder. `tool/save_report.py <log> <report.json>`
puts the parts together.

## The automated extraction run

For every fixture, for a video recorded just then with the first camera,
and for a long video if one is named: what the platform says about the
file, the sound as a WAV file (16 kHz mono, 44.1 kHz stereo) with its time,
three seconds of sound in memory (checked for 440 Hz), frames at six times
with *exact* and with *the nearest key frame is enough* (each checked for
its frame number), ten frames at an interval, and a strip of ten thumbnails.

| `--dart-define` | Meaning |
| --- | --- |
| `PROBE_AUTO=extraction` | start the run instead of the menu |
| `PROBE_LONG_FILE=<path>` | also measure this video (`tool/make_fixtures.sh long <out>` writes one of an hour) |
| `PROBE_SKIP=recorded,<fixture>` | parts to leave out |
| `PROBE_KEEP=true` | keep every frame as `frame_<video>_<exact\|key>_<ms>.jpg`; `tool/frame_numbers.py <folder>` reads their numbers where the run cannot (no graphics context, as over SSH) |
| `PROBE_EXIT=true` | end the application when the run is over (desktop) |

It is run like the recording run (below), with `PROBE_AUTO=extraction`; on
Linux `PROBE_RUN=extraction bash tool/linux_run.sh`. On macOS the
application is sandboxed: a long video has to lie in its container
(`~/Library/Containers/de.tom.tomMediaProbe/Data/tmp/`).

## The automated transcript run

Decodes every speech fixture to 16 kHz mono through the extraction plugin,
then for every model found: its load time and memory, and per fixture the
word error rate against the reference, the real-time factor, the segments,
the detected language and the word times; then the platform's recognizer
over the fixtures as WAV files; then five seconds recorded from the
microphone and transcribed with Whisper tiny.

| `--dart-define` | Meaning |
| --- | --- |
| `PROBE_AUTO=transcript` | start the run instead of the menu |
| `PROBE_ENGINES=whisper-base,parakeet-v3,platform` | the engines to run; empty runs all |
| `PROBE_THREADS=4` | threads of the on-device engine |
| `PROBE_MODELS=<folder or url>` | where the models are |
| `PROBE_MODEL_URL=<url>` | download missing model files from there |
| `PROBE_SKIP=recorded,<fixture>` | parts to leave out |
| `PROBE_EXIT=true` | end the application when the run is over (desktop) |

On Android the report is also written to
`/sdcard/Android/data/de.tom.tom_media_probe/files/` for `adb pull`. On
macOS, Apple's recognizer is asked for permission only when the probe is
started through Launch Services (`open -n -W --stdout <log>
build/macos/Build/Products/Release/tom_media_probe.app`), and answers only
while Dictation is switched on.

### Running it

Both runs: `tool/run_until_done.py <log> <seconds> <command…>` runs a command, copies
its output to the log and ends it once the run printed `PROBE_DONE`.

- **macOS, Windows, Linux:** `flutter build <platform> --release
  --dart-define=PROBE_AUTO=recording --dart-define=PROBE_EXIT=true`, then
  start the built application with its output in a file.
- **Linux over SSH:** `tool/linux_run.sh` builds, starts a private PulseAudio
  with two virtual microphones and runs the application on the X display in
  `PROBE_DISPLAY`. `record` needs `parecord` and `ffmpeg` on the `PATH`
  (`PROBE_PATH` adds a folder).
- **Web:** `flutter run -d chrome --dart-define=PROBE_AUTO=recording
  --web-browser-flag=--use-fake-ui-for-media-stream
  --web-browser-flag=--use-fake-device-for-media-stream` (debug mode: a
  release build prints nothing to the terminal).
- **iOS simulator:** `xcrun simctl privacy <device> grant microphone
  de.tom.tomMediaProbe`, then `flutter run -d <device>
  --dart-define=PROBE_AUTO=recording`. The simulator has no camera.
- **Android emulator:** build the APK with the define, install it, grant
  `RECORD_AUDIO` and `CAMERA` with `adb shell pm grant de.tom.tom_media_probe
  …`, start the activity and read `adb logcat -s flutter`.
