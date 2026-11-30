# Music fixtures

Generated sound for the analysis probe, written by
`tool/make_analysis_fixtures.py` on 2026-11-30. Nothing here is recorded;
the script makes every sample, so tempo and key are known.

| File | What | Tempo | Key | Length |
| --- | --- | --- | --- | --- |
| `m090_a_minor.flac` | drums, bass on every beat, chords, a melody | 90 BPM | A minor | 30 s |
| `m120_c_major.flac` | the same | 120 BPM | C major | 30 s |
| `m140_e_major.flac` | the same | 140 BPM | E major | 30 s |
| `tone_1k.flac` | 1 kHz sine at -20 dBFS peak, as EBU Tech 3341 uses to check a loudness meter | – | – | 20 s |

All 44.1 kHz mono FLAC. Beside each, `<name>.json` holds `bpm` and `key`
where they apply, and `loudness`: what FFmpeg's `ebur128` filter measures
for the file decoded to mono at 48 kHz, the way the probe reads it
(integrated loudness, loudness range, the largest short-term loudness, the
sample peak). FFmpeg is the reference meter on the machine that wrote the
fixtures; nothing of it is shipped.

## Source and licence

Made by the script, BSD-3 like the probe. Real music (a recording with
vocals, a live tempo, a modulation) is not among the fixtures.

<!-- markdownlint-disable-file MD013 -->
