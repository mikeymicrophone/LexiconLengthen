#!/bin/sh
set -eu

# Pin the model and both style vectors to one ONNX Community release. Only
# Xcode fetches these assets. Pronunciation on the device is fully offline.
base="https://huggingface.co/onnx-community/Kokoro-82M-v1.0-ONNX/resolve/1939ad2a8e416c0acfeecc08a694d14ef25f2231"
prepare_asset() {
    source_path="$1"
    checksum="$2"
    destination="$3"
    cached="$DERIVED_FILE_DIR/${source_path##*/}"
    if [ ! -f "$cached" ] || [ "$(shasum -a 256 "$cached" | cut -d ' ' -f 1)" != "$checksum" ]; then
        curl --fail --silent --show-error --location --proto '=https' --retry 3 \
            --connect-timeout 15 --max-time 240 "$base/$source_path" --output "$cached"
        if [ "$(shasum -a 256 "$cached" | cut -d ' ' -f 1)" != "$checksum" ]; then
            echo "error: Unexpected Kokoro asset checksum for $source_path" >&2
            exit 1
        fi
    fi
    cp "$cached" "$destination"
}

prepare_asset onnx/model_quantized.onnx fbae9257e1e05ffc727e951ef9b9c98418e6d79f1c9b6b13bd59f5c9028a1478 "$SCRIPT_OUTPUT_FILE_0"
prepare_asset voices/af_heart.bin d583ccff3cdca2f7fae535cb998ac07e9fcb90f09737b9a41fa2734ec44a8f0b "$SCRIPT_OUTPUT_FILE_1"
prepare_asset voices/am_michael.bin 1d1f21dd8da39c30705cd4c75d039d265e9bc4a2a93ed09bc9e1b1225eb95ba1 "$SCRIPT_OUTPUT_FILE_2"
