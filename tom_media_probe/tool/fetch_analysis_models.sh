#!/bin/bash
# Downloads the models the analysis probe uses into a folder (about 90 MB),
# from k2-fsa/sherpa-onnx's releases, beside the speech models of
# tool/fetch_speech_models.sh (the same folder may hold both).
#
#   bash tool/fetch_analysis_models.sh <folder>
#
# pyannote segmentation 3.0 (MIT), 3D-Speaker CAM++ speaker embedding
# trained on VoxCeleb (Apache-2.0), CED mini audio tagging (Apache-2.0) and
# the Silero voice activity detector (MIT).
set -eu
mkdir -p "$1"
cd "$1"
base=https://github.com/k2-fsa/sherpa-onnx/releases/download
curl -sL "$base/speaker-segmentation-models/sherpa-onnx-pyannote-segmentation-3-0.tar.bz2" | tar xj
curl -sL -o 3dspeaker_speech_campplus_sv_en_voxceleb_16k.onnx \
  "$base/speaker-recongition-models/3dspeaker_speech_campplus_sv_en_voxceleb_16k.onnx"
curl -sL "$base/audio-tagging-models/sherpa-onnx-ced-mini-audio-tagging-2024-04-19.tar.bz2" | tar xj
[ -f silero_vad.onnx ] || curl -sL -o silero_vad.onnx "$base/asr-models/silero_vad.onnx"
du -sh ./*
