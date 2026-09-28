#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p Voice
cp "$HOME/Library/Application Support/Audiobookify/voices/sk_SK-lili-medium.onnx"* Voice/
