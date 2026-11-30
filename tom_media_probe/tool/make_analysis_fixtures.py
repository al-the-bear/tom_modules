#!/usr/bin/env python3
"""Writes the analysis probe's own fixtures and reference values.

    python3 tool/make_analysis_fixtures.py

1. Music (assets/music/): three pieces of 30 s, generated here, whose tempo
   and key are known because they are made so: drums (kick, snare, hi-hat),
   a bass on every beat and a chord progression in the key, 44.1 kHz mono
   FLAC. `<name>.json` holds `bpm` and `key`.
2. A test tone (assets/music/tone_1k.flac): 1 kHz sine at -20 dBFS peak,
   20 s, the kind EBU Tech 3341 uses to check a loudness meter.
3. Speech marks (assets/speech/<name>.json, key `speech`): where the clean
   speech fixtures hold speech, read off the clean signal (10 ms frames
   above -45 dBFS, gaps under 0.2 s closed, pieces under 0.1 s dropped).
   The noisy fixtures get the marks of their clean counterpart.
4. A dialogue (assets/speech/en_dialogue.flac): two speakers of
   LibriSpeech (CC-BY-4.0, `openslr/librispeech_asr` on Hugging Face,
   validation set "clean"), speaker 2277 and speaker 1272, four utterances
   each, taking turns, 0.5 s apart, each levelled; with its reference text,
   sentence times and speakers. FLEURS names no speakers, and each of its
   recordings is read by someone else, so its fixtures hold five or six
   voices each; every sentence gets a `voice` key naming its recording
   (FLEURS) or its speaker (LibriSpeech), which is what speaker separation
   is checked against.
5. Loudness references (`loudness` in every fixture's JSON): what FFmpeg's
   `ebur128` filter measures for the file decoded to mono at 48 kHz, the way
   the probe reads it: integrated loudness, loudness range, the largest
   short-term loudness and the sample peak. FFmpeg is used as the reference
   meter on the machine that writes the fixtures; nothing of it is shipped.

Needs ffmpeg and numpy.
"""
import json
import os
import urllib.request
import re
import subprocess

import numpy as np

HERE = os.path.join(os.path.dirname(__file__), '..', 'assets')
RATE = 44100
NOTES = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B']


def flac(path, samples, rate):
    pcm = (np.clip(samples, -1, 1) * 32767).astype('<i2').tobytes()
    subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-y',
                    '-f', 's16le', '-ar', str(rate), '-ac', '1', '-i', '-',
                    '-c:a', 'flac', path], input=pcm, check=True)


def decode(path, rate):
    pcm = subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error',
                          '-i', path, '-f', 'f32le', '-ac', '1', '-ar',
                          str(rate), '-'], capture_output=True,
                         check=True).stdout
    return np.frombuffer(pcm, dtype='<f4')


def ebur128(path):
    """FFmpeg's EBU R128 meter over the file as mono at 48 kHz."""
    out = subprocess.run(
        ['ffmpeg', '-hide_banner', '-nostats', '-i', path, '-ac', '1', '-ar',
         '48000', '-af', 'ebur128=peak=sample', '-f', 'null',
         '-'], capture_output=True, text=True).stderr
    shorts = [float(m) for m in re.findall(r' S:\s*(-?[\d.]+)', out)
              if float(m) > -70]
    summary = out[out.rindex('Summary:'):]
    def value(name):
        return float(re.search(name + r':\s*(-?[\d.]+)', summary).group(1))
    return {'integratedLufs': value(r'\bI'),
            'rangeLu': value('LRA'),
            'shortTermMaxLufs': max(shorts) if shorts else None,
            'samplePeakDbfs': value('Peak'),
            'meter': 'FFmpeg ebur128, mono, 48 kHz'}


def tone(freq, length, rate, decay=3.0):
    t = np.arange(int(length * rate)) / rate
    return np.sin(2 * np.pi * freq * t) * np.exp(-decay * t)


def note_hz(name, octave):
    return 440.0 * 2 ** ((NOTES.index(name) + 12 * (octave + 1) - 69) / 12)


def chord(root, minor):
    third = 3 if minor else 4
    i = NOTES.index(root)
    return [NOTES[i], NOTES[(i + third) % 12], NOTES[(i + 7) % 12]]


def piece(bpm, key, minor, seconds=30, seed=1):
    rng = np.random.default_rng(seed)
    n = int(seconds * RATE)
    out = np.zeros(n)
    beat = 60.0 / bpm
    tonic = NOTES.index(key)
    scale = [0, 2, 3, 5, 7, 8, 10] if minor else [0, 2, 4, 5, 7, 9, 11]
    # i–VI–III–VII in minor, I–V–vi–IV in major (degrees of the scale).
    degrees = [0, 5, 2, 6] if minor else [0, 4, 5, 3]
    qualities = ([True, False, False, False] if minor
                 else [False, False, True, False])
    bar = 4 * beat
    for b in range(int(seconds / beat) + 1):
        start = int(b * beat * RATE)
        if start >= n:
            break
        bar_index = int(b * beat / bar) % 4
        root = NOTES[(tonic + scale[degrees[bar_index]]) % 12]
        # Drums: kick on 1 and 3, snare on 2 and 4, hi-hat on every eighth.
        if b % 2 == 0:
            t = np.arange(int(0.15 * RATE)) / RATE
            kick = np.sin(2 * np.pi * (100 * t - 160 * t * t)) * np.exp(-25 * t)
            out[start:start + len(kick)] += 0.8 * kick[:n - start]
        else:
            snare = rng.standard_normal(int(0.12 * RATE)) * np.exp(
                -30 * np.arange(int(0.12 * RATE)) / RATE)
            out[start:start + len(snare)] += 0.35 * snare[:n - start]
        for half in (0, 1):
            s = start + int(half * beat / 2 * RATE)
            hat = np.diff(rng.standard_normal(int(0.03 * RATE) + 1)) * np.exp(
                -120 * np.arange(int(0.03 * RATE)) / RATE)
            if s < n:
                out[s:s + len(hat)] += 0.08 * hat[:n - s]
        # Bass: the chord's root, an octave low, on every beat.
        bass = tone(note_hz(root, 2), beat * 0.9, RATE, 4)
        out[start:start + len(bass)] += 0.3 * bass[:n - start]
        # Chord: on the first beat of each bar, held for the bar.
        if b % 4 == 0:
            for name in chord(root, qualities[bar_index]):
                for harmonic, gain in ((1, 0.12), (2, 0.05), (3, 0.03)):
                    c = tone(note_hz(name, 4) * harmonic, bar, RATE, 0.8)
                    out[start:start + len(c)] += gain * c[:n - start]
            # A melody note of the scale on each beat of the bar.
        mel = NOTES[(tonic + scale[(b * 3) % 7]) % 12]
        m = tone(note_hz(mel, 5), beat * 0.8, RATE, 5)
        out[start:start + len(m)] += 0.06 * m[:n - start]
    return out / np.max(np.abs(out)) * 0.7


def speech_marks(path, rate=16000):
    samples = decode(path, rate)
    frame = rate // 100
    count = len(samples) // frame
    rms = np.sqrt(np.mean(samples[:count * frame].reshape(count, frame) ** 2,
                          axis=1))
    loud = 20 * np.log10(rms + 1e-12) > -45
    spans, start = [], None
    for i, on in enumerate(loud):
        if on and start is None:
            start = i
        elif not on and start is not None:
            spans.append([start, i])
            start = None
    if start is not None:
        spans.append([start, count])
    merged = []
    for s in spans:
        if merged and s[0] - merged[-1][1] < 20:
            merged[-1][1] = s[1]
        else:
            merged.append(s)
    return [[round(a / 100, 2), round(b / 100, 2)] for a, b in merged
            if b - a >= 10]


DIALOGUE = [('2277-149896-0000', 0), ('1272-128104-0012', 1185),
            ('2277-149896-0001', 0), ('1272-128104-0013', 1185),
            ('2277-149896-0002', 0), ('1272-135031-0000', 1185),
            ('2277-149896-0005', 0), ('1272-135031-0003', 1185)]


def librispeech(utterance, near):
    """One utterance of LibriSpeech's clean validation set: its text and
    16 kHz samples, found among the 30 rows from `near` on."""
    url = ('https://datasets-server.huggingface.co/rows?dataset='
           'openslr/librispeech_asr&config=clean&split=validation'
           f'&offset={near}&length=30')
    for row in json.load(urllib.request.urlopen(url))['rows']:
        r = row['row']
        if r['id'] == utterance:
            audio = r['audio'][0] if isinstance(r['audio'], list) else r['audio']
            data = urllib.request.urlopen(audio['src']).read()
            pcm = subprocess.run(['ffmpeg', '-hide_banner', '-loglevel',
                                  'error', '-i', '-', '-f', 'f32le', '-ac',
                                  '1', '-ar', '16000', '-'], input=data,
                                 capture_output=True, check=True).stdout
            return r['text'], r['speaker_id'], np.frombuffer(pcm, '<f4')
    raise SystemExit(f'{utterance} not found near {near}')


def level(samples, target_db=-23.0):
    frame = 800
    n = len(samples) // frame
    rms = np.sqrt(np.mean(samples[:n * frame].reshape(n, frame) ** 2, axis=1))
    loud = np.sort(rms)[n // 2:]
    return samples * (10 ** (target_db / 20) / max(np.sqrt(np.mean(loud ** 2)),
                                                   1e-9))


def dialogue(speech):
    parts, sentences, at = [], [], 0.0
    gap = np.zeros(8000, dtype=np.float32)
    for utterance, near in DIALOGUE:
        text, speaker, samples = librispeech(utterance, near)
        samples = level(samples)
        if parts:
            parts.append(gap)
            at += 0.5
        sentences.append({'start': round(at, 3),
                          'end': round(at + len(samples) / 16000, 3),
                          'speaker': f'speaker {speaker}',
                          'voice': f'librispeech:{speaker}',
                          'librispeechId': utterance,
                          'text': text.capitalize() + '.'})
        parts.append(samples)
        at += len(samples) / 16000
    samples = np.concatenate(parts)
    path = os.path.join(speech, 'en_dialogue.flac')
    flac(path, samples, 16000)
    with open(os.path.join(speech, 'en_dialogue.txt'), 'w') as f:
        f.write('\n'.join(s['text'] for s in sentences) + '\n')
    update(os.path.join(speech, 'en_dialogue.json'),
           source='LibriSpeech validation "clean" (openslr/librispeech_asr, '
           'CC-BY-4.0)', seconds=round(len(samples) / 16000, 3),
           sentences=sentences)


def update(json_path, **values):
    data = json.load(open(json_path, encoding='utf-8')) if os.path.exists(
        json_path) else {}
    data.update(values)
    with open(json_path, 'w', encoding='utf-8') as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
        f.write('\n')


def main():
    music = os.path.join(HERE, 'music')
    os.makedirs(music, exist_ok=True)
    for name, bpm, key, minor in (('m090_a_minor', 90, 'A', True),
                                  ('m120_c_major', 120, 'C', False),
                                  ('m140_e_major', 140, 'E', False)):
        path = os.path.join(music, name + '.flac')
        flac(path, piece(bpm, key, minor), RATE)
        update(os.path.join(music, name + '.json'), bpm=bpm,
               key=f'{key} {"minor" if minor else "major"}',
               source='generated by tool/make_analysis_fixtures.py',
               loudness=ebur128(path))
        print(name)
    t = np.arange(20 * RATE) / RATE
    path = os.path.join(music, 'tone_1k.flac')
    flac(path, 10 ** (-20 / 20) * np.sin(2 * np.pi * 1000 * t), RATE)
    update(os.path.join(music, 'tone_1k.json'),
           source='1 kHz sine at -20 dBFS peak, generated',
           loudness=ebur128(path))
    speech = os.path.join(HERE, 'speech')
    dialogue(speech)
    marks = speech_marks(os.path.join(speech, 'en_dialogue.flac'))
    update(os.path.join(speech, 'en_dialogue.json'), speech=marks)
    for name in os.listdir(speech):
        if name.endswith('.json') and not name.startswith('en_dialogue'):
            path = os.path.join(speech, name)
            data = json.load(open(path, encoding='utf-8'))
            for sentence in data['sentences']:
                sentence['voice'] = 'fleurs:' + sentence['file']
            update(path, sentences=data['sentences'])
    for lang in ('en', 'de'):
        for kind in ('clean', 'two'):
            marks = speech_marks(os.path.join(speech, f'{lang}_{kind}.flac'))
            update(os.path.join(speech, f'{lang}_{kind}.json'), speech=marks)
            if kind == 'clean':
                update(os.path.join(speech, f'{lang}_noisy.json'),
                       speech=marks)
    for name in sorted(os.listdir(speech)):
        if name.endswith('.flac'):
            update(os.path.join(speech, name[:-5] + '.json'),
                   loudness=ebur128(os.path.join(speech, name)))
            print(name)


if __name__ == '__main__':
    main()
