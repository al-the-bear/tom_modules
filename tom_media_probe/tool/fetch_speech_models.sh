#!/bin/bash
# Downloads the speech models the transcript probe measures into a folder,
# from the `asr-models` release of k2-fsa/sherpa-onnx (about 1.4 GB packed,
# 2.6 GB unpacked).
#
#   bash tool/fetch_speech_models.sh <folder>
#
# Whisper tiny, base and small (OpenAI, MIT), NVIDIA Parakeet TDT 0.6b v3
# (CC-BY-4.0) and the Silero voice activity detector (MIT). Give the folder
# to the probe with --dart-define=PROBE_MODELS=<folder>, or serve it with
# tool/serve_models.py and --dart-define=PROBE_MODEL_URL=<url>.
set -eu
mkdir -p "$1"
cd "$1"
base=https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models
for model in sherpa-onnx-whisper-tiny sherpa-onnx-whisper-base \
    sherpa-onnx-whisper-small sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8; do
  curl -sL "$base/$model.tar.bz2" | tar xj
done
curl -sL -o silero_vad.onnx "$base/silero_vad.onnx"
du -sh ./*
