# Speech fixtures

Six recordings of read speech and one video for the transcript probe,
written by `tool/make_speech_fixtures.py` on 2026-11-30.

| File | Language | What | Length |
| --- | --- | --- | --- |
| `en_clean.flac` | English | five sentences, five women reading | 41.9 s |
| `en_noisy.flac` | English | `en_clean` with pink noise at 5 dB SNR | 41.9 s |
| `en_two.flac` | English | six sentences, a man and a woman taking turns | 61.2 s |
| `de_clean.flac` | German | five sentences, five women reading | 45.5 s |
| `de_noisy.flac` | German | `de_clean` with pink noise at 5 dB SNR | 45.5 s |
| `de_two.flac` | German | six sentences, a man and a woman taking turns | 61.8 s |
| `en_clean.mp4` | English | `en_clean`'s sound under a still picture (H.264, AAC 64 kbit/s) | 41.9 s |

All sound is 16 kHz mono. Beside each FLAC file:

- `<name>.txt` — the reference text, one sentence a line: FLEURS's own
  transcription of each recording, made by people when the corpus was
  built. It keeps digits and punctuation as written (`11.00 Uhr`, `88%`);
  a transcript that writes a number in words counts as an error against it.
- `<name>.json` — where each sentence lies (start and end in seconds,
  including the silence FLEURS leaves around a recording), who reads it
  (`male` / `female`), and its FLEURS id and file.

Between two sentences 0.7 s of silence. Each recording was brought to the
same level before joining (FLEURS's recordings differ by more than 20 dB).

## Source and licence

From **FLEURS** (Google; Conneau et al., "FLEURS: Few-shot Learning
Evaluation of Universal Representations of Speech", 2022), as published on
Hugging Face as `google/fleurs`, under the **Creative Commons Attribution
4.0 International** licence (CC-BY-4.0): English from the `en_us`
development set, German from the `de_de` training set (FLEURS's German
development set is read by men only). The recordings were cut, levelled,
joined, mixed with generated noise and re-encoded; the sentences and the
voices are FLEURS's. Attribution as required by CC-BY-4.0 is this section;
the JSON files name every recording used.

The noise is generated (pink noise from a fixed seed) and the video's
picture is a plain colour, both made by the script.

<!-- markdownlint-disable-file MD013 -->
