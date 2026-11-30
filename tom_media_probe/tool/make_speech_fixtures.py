#!/usr/bin/env python3
"""Writes the probe's speech fixtures into assets/speech/ from FLEURS.

    python3 tool/make_speech_fixtures.py <folder>

<folder> holds, as published on Hugging Face (google/fleurs, CC-BY-4.0),
FLEURS's English development set and German training set (its German
development set is read by men only):

    en_us.dev.tsv    en_us.dev.tar.gz     (data/en_us/dev.tsv, data/en_us/audio/dev.tar.gz)
    de_de.train.tsv  de_de.train.tar.gz   (data/de_de/train.tsv, data/de_de/audio/train.tar.gz)

For each language three fixtures, 16 kHz mono FLAC, with their reference
text beside them (`<name>.txt`, FLEURS's own transcription of each
sentence) and where each sentence lies (`<name>.json`):

    <lang>_clean     five sentences, one reader each, read by women
    <lang>_two       six sentences, a man and a woman taking turns
    <lang>_noisy     <lang>_clean with pink noise at 5 dB SNR

and one video, `en_clean.mp4`: en_clean's sound under a still picture
(H.264, AAC), for the transcript of a video through extraction.

Sentences are taken in the order of their FLEURS id, 0.7 s of silence
between two. Each clip is brought to the same level first (the loudest
half of its 50 ms frames at -23 dBFS): FLEURS's clips differ by more than
20 dB, and a quiet clip beside a loud one is a test of the voice detector,
not of the recognizer. Needs ffmpeg and numpy.
"""
import csv
import json
import os
import subprocess
import sys
import tarfile

import numpy as np

RATE = 16000
GAP = 0.7
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'speech')


def read_rows(tsv):
    rows = list(csv.reader(open(tsv, encoding='utf-8'), delimiter='\t',
                           quoting=csv.QUOTE_NONE))
    by_id = {}
    for row in rows:
        by_id.setdefault(int(row[0]), []).append(row)
    return dict(sorted(by_id.items()))


def load_clips(path, names):
    """The clips named, as float samples (FLEURS's clips are 32-bit float
    WAVs), read in one pass over the archive."""
    clips = {}
    with tarfile.open(path, mode='r|gz') as archive:
        for member in archive:
            name = os.path.basename(member.name)
            if name in names and name not in clips:
                data = archive.extractfile(member).read()
                pcm = subprocess.run(
                    ['ffmpeg', '-hide_banner', '-loglevel', 'error', '-i', '-',
                     '-f', 'f32le', '-ac', '1', '-ar', str(RATE), '-'],
                    input=data, capture_output=True, check=True).stdout
                clips[name] = level(np.frombuffer(pcm, dtype='<f4').copy())
                if len(clips) == len(names):
                    break
    return clips


def level(samples, target_db=-23.0):
    """Scales a clip so that the loudest half of its 50 ms frames has an
    RMS of `target_db` dBFS."""
    frame = RATE // 20
    n = len(samples) // frame
    rms = np.sqrt(np.mean(samples[:n * frame].reshape(n, frame) ** 2, axis=1))
    loud = np.sort(rms)[n // 2:]
    current = np.sqrt(np.mean(loud ** 2))
    return samples * (10 ** (target_db / 20) / max(current, 1e-9))


def choose(by_id, genders):
    """One reader per sentence, of the genders asked for in turn."""
    chosen = []
    for rows in by_id.values():
        want = genders[len(chosen) % len(genders)]
        row = next((r for r in rows if r[6] == want), None)
        if row is not None and 4 <= int(row[5]) / RATE <= 14:
            chosen.append(row)
        if len(chosen) == len(genders) * (5 if len(genders) == 1 else 3):
            break
    return chosen


def build(clips, rows):
    parts, spans, at = [], [], 0.0
    gap = np.zeros(int(GAP * RATE), dtype=np.float32)
    for row in rows:
        samples = clips[row[1]]
        if parts:
            parts.append(gap)
            at += GAP
        spans.append({'start': round(at, 3),
                      'end': round(at + len(samples) / RATE, 3),
                      'speaker': row[6].lower(),
                      'fleursId': int(row[0]),
                      'file': row[1],
                      'text': row[2]})
        parts.append(samples)
        at += len(samples) / RATE
    return np.concatenate(parts), spans


def pink_noise(n, seed):
    rng = np.random.default_rng(seed)
    spectrum = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n)
    f[0] = f[1]
    noise = np.fft.irfft(spectrum / np.sqrt(f), n)
    return noise / np.sqrt(np.mean(noise ** 2))


def write(name, samples, spans, source):
    os.makedirs(OUT, exist_ok=True)
    pcm = (np.clip(samples, -1, 1) * 32767).astype('<i2').tobytes()
    path = os.path.join(OUT, name + '.flac')
    subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-y',
                    '-f', 's16le', '-ar', str(RATE), '-ac', '1', '-i', '-',
                    '-c:a', 'flac', path], input=pcm, check=True)
    with open(os.path.join(OUT, name + '.txt'), 'w', encoding='utf-8') as f:
        f.write('\n'.join(s['text'] for s in spans) + '\n')
    with open(os.path.join(OUT, name + '.json'), 'w', encoding='utf-8') as f:
        json.dump({'source': source, 'seconds': round(len(samples) / RATE, 3),
                   'sentences': spans}, f, indent=2, ensure_ascii=False)
        f.write('\n')
    print(name, round(len(samples) / RATE, 1), 's,', len(spans), 'sentences')


def main():
    folder = sys.argv[1]
    for lang, code, split in (('en', 'en_us', 'dev'), ('de', 'de_de', 'train')):
        by_id = read_rows(os.path.join(folder, f'{code}.{split}.tsv'))
        source = f'FLEURS {code} {split} (google/fleurs, CC-BY-4.0)'
        clean_rows = choose(by_id, ['FEMALE'])
        used = {int(r[0]) for r in clean_rows}
        rest = {k: v for k, v in by_id.items() if k not in used}
        two_rows = choose(rest, ['MALE', 'FEMALE'])
        clips = load_clips(os.path.join(folder, f'{code}.{split}.tar.gz'),
                           {r[1] for r in clean_rows + two_rows})
        clean, clean_spans = build(clips, clean_rows)
        two, two_spans = build(clips, two_rows)
        write(f'{lang}_clean', clean, clean_spans, source)
        write(f'{lang}_two', two, two_spans, source)
        speech = np.sqrt(np.mean(clean ** 2))
        noise = pink_noise(len(clean), 7) * speech / (10 ** (5 / 20))
        write(f'{lang}_noisy', clean + noise, clean_spans,
              source + ', with pink noise at 5 dB SNR')
    subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-y',
                    '-f', 'lavfi', '-i', 'color=c=0x1f6f78:s=320x240:r=5',
                    '-i', os.path.join(OUT, 'en_clean.flac'), '-shortest',
                    '-c:v', 'libx264', '-tune', 'stillimage', '-pix_fmt',
                    'yuv420p', '-c:a', 'aac', '-b:a', '64k',
                    os.path.join(OUT, 'en_clean.mp4')], check=True)
    print('en_clean.mp4')


if __name__ == '__main__':
    main()
