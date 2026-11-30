# tom_media_extract_probe

The extraction half of [tom_media_probe](../README.md): audio and still
frames out of a video file, over what each platform brings.

| Platform | Demuxing and decoding | Image |
| --- | --- | --- |
| macOS, iOS | `AVAssetReader`, `AVAssetImageGenerator` (`darwin/`, one Swift file for both) | ImageIO JPEG |
| Android | `MediaExtractor` with `MediaCodec`, `MediaMetadataRetriever` | `Bitmap.compress` JPEG |
| Windows | Media Foundation Source Reader | Windows Imaging Component JPEG |
| Linux | the system's GStreamer (`uridecodebin`, `appsink`) | `jpegenc` |
| Web | Web Audio `decodeAudioData`, a `<video>` element drawn to a canvas | `canvas.toBlob` JPEG |

One method channel, `tom_media_probe/extract`, with five calls
(`lib/tom_media_extract_probe.dart`): `info`, `audioToWav`, `audioPcm`,
`frame` and `transcribe` (the platform's recognizer over a file: Apple's
Speech framework, Android's `SpeechRecognizer`). A probe, not a product:
`publish_to: none`, BSD-3, skipped by buildkit.

`audioPcm` with `startMs` and `durationMs` gives that range to the sample,
so that a long file can be read in chunks that neither overlap nor leave a
gap. On macOS and iOS a range of a sound file is read through
`AVAudioFile`, which seeks to the exact sample (`AVAssetReader` with a time
range loses part of a FLAC range that does not start at 0 s), and a video's
through `AVAssetReader`; on Android and Windows the decoded buffers (23 ms
and more) are cut at the range's edges; GStreamer's accurate seek gives the
range on Linux; in the browser the whole file is decoded and the range cut
from it. The duration `info` reports is not exact (Media Foundation
gives a FLAC file's in whole seconds; AVFoundation's is up to 0.1 s
longer than the samples): read until a chunk comes back short.
