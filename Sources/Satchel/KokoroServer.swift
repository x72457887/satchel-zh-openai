// Satchel · KokoroServer.swift

import SwiftUI
import AppKit
import Foundation
import AVFoundation
import Speech
import PDFKit
import Vision
import ImageIO
import UserNotifications
import EventKit
import Contacts
import ApplicationServices
import CryptoKit
import Network
import UniformTypeIdentifiers

/// The helper that keeps the Kokoro voice loaded. Satchel writes it onto the USB at start-up.
enum KokoroServerSource {
    static let script = #"""
#!/usr/bin/env python3
# kokoro_server.py - keeps the Kokoro voice loaded so speech starts quickly.
#
# Started by Satchel:  python kokoro_server.py <model.onnx> <voices.bin>
# Protocol: one JSON object per line on stdin, one JSON object per line on stdout.
#   in : {"id": "...", "text": "...", "voice": "bf_emma", "speed": 1.0, "out_dir": "/path"}
#   in : {"cancel": "<id>"}
#   out: {"ready": true}                                  model loaded
#   out: {"id": "...", "n": 0, "file": "/path/x.wav", "last": false}   one per chunk of speech
#   out: {"id": "...", "final": true}                      request finished
#   out: {"id": "...", "error": "...", "final": true}
#   out: {"fatal": "..."}                                  could not start
# The text is cut into sentences so the first sentence can be played while the rest is still
# being generated. When stdin closes (Satchel quit) the server exits.

import json
import os
import queue
import re
import sys
import threading

REAL_STDOUT = sys.stdout
sys.stdout = sys.stderr  # stray library prints must never corrupt the protocol


def emit(obj):
    REAL_STDOUT.write(json.dumps(obj) + "\n")
    REAL_STDOUT.flush()


def split_text(text, first_max=140, max_len=260):
    text = re.sub(r"\s+", " ", text).strip()
    if not text:
        return []
    sentences = re.split(r"(?<=[.!?])\s+", text)
    chunks = []
    current = ""
    for sentence in sentences:
        pieces = [sentence]
        if len(sentence) > max_len:
            pieces = re.split(r"(?<=[,;:])\s+", sentence)
        for piece in pieces:
            limit = first_max if not chunks else max_len
            if current and len(current) + 1 + len(piece) > limit:
                chunks.append(current)
                current = piece
            else:
                current = (current + " " + piece).strip()
    if current:
        chunks.append(current)
    final = []
    for chunk in chunks:
        while len(chunk) > (400 if final else 180):
            limit = 400 if final else 180
            cut = chunk.rfind(" ", 0, limit)
            if cut < 60:
                cut = limit
            final.append(chunk[:cut].strip())
            chunk = chunk[cut:].strip()
        if chunk:
            final.append(chunk)
    return final


def main():
    if len(sys.argv) != 3:
        emit({"fatal": "usage: kokoro_server.py model voices"})
        return 2
    model, voices = sys.argv[1], sys.argv[2]
    try:
        import soundfile
        from kokoro_onnx import Kokoro

        engine = Kokoro(model, voices)
    except Exception as error:
        emit({"fatal": "%s: %s" % (type(error).__name__, error)})
        return 1
    emit({"ready": True})

    requests = queue.Queue()
    cancelled = set()
    lock = threading.Lock()

    def reader():
        for line in sys.stdin:
            line = line.strip()
            if not line:
                continue
            try:
                message = json.loads(line)
            except ValueError:
                continue
            if not isinstance(message, dict):
                continue
            if "cancel" in message:
                with lock:
                    cancelled.add(str(message["cancel"]))
                continue
            requests.put(message)
        requests.put(None)

    threading.Thread(target=reader, daemon=True).start()

    def is_cancelled(request_id):
        with lock:
            return request_id in cancelled

    while True:
        message = requests.get()
        if message is None:
            break
        request_id = str(message.get("id", ""))
        try:
            if is_cancelled(request_id):
                emit({"id": request_id, "final": True, "cancelled": True})
                continue
            voice = str(message.get("voice", "bf_emma"))
            speed = min(2.0, max(0.5, float(message.get("speed", 1.0))))
            out_dir = str(message["out_dir"])
            os.makedirs(out_dir, exist_ok=True)
            language = "en-gb" if voice[:1] == "b" else "en-us"
            chunks = split_text(str(message.get("text", "")))
            if not chunks:
                emit({"id": request_id, "error": "there is no text to speak", "final": True})
                continue
            for number, chunk in enumerate(chunks):
                if is_cancelled(request_id):
                    break
                samples, rate = engine.create(chunk, voice=voice, speed=speed, lang=language)
                path = os.path.join(out_dir, "%s-%03d.wav" % (request_id, number))
                temporary = path + ".part"
                soundfile.write(temporary, samples, rate, format="WAV")
                os.replace(temporary, path)
                if is_cancelled(request_id):
                    try:
                        os.remove(path)
                    except OSError:
                        pass
                    break
                emit({"id": request_id, "n": number, "file": path, "last": number == len(chunks) - 1})
            emit({"id": request_id, "final": True})
        except Exception as error:
            emit({"id": request_id, "error": "%s: %s" % (type(error).__name__, error), "final": True})
        finally:
            with lock:
                cancelled.discard(request_id)
    return 0


if __name__ == "__main__":
    sys.exit(main())
"""#
}


// MARK: attachments shown in the chat


/// Installs Python, the Kokoro packages and the voice files into the Satchel folder. Run by setup.
enum KokoroInstallerSource {
    static let script = #"""
#!/bin/bash
# Installs the Kokoro neural voice into the Satchel folder. Run by Satchel's setup.
# Needs the internet once (about 300 MB). Afterwards the voice runs fully offline.
# No sudo, no Xcode, no system Python. Everything goes inside the Satchel folder:
#     $BASE/Engine/Kokoro   (Python, packages, helper)
#     $BASE/Models/Kokoro   (voice model files)

set -euo pipefail

BASE="${BASE:?the Satchel folder was not given}"
KDIR="$BASE/Engine/Kokoro"
MDIR="$BASE/Models/Kokoro"
VENV="$KDIR/.venv"
HELPER="$KDIR/kokoro_speak.py"
MODEL="$MDIR/kokoro-v1.0.int8.onnx"
VOICES="$MDIR/voices-v1.0.bin"
DL="$KDIR/.download"
REL="https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.1"
UV_URL="https://github.com/astral-sh/uv/releases/latest/download/uv-aarch64-apple-darwin.tar.gz"
UV="$KDIR/uv-bin/uv"

die() { echo; echo "STOPPED: $*" >&2; exit 1; }
size_of() { wc -c < "$1" | tr -d ' '; }

cleanup() { rm -rf "$DL" "$KDIR/.uvcache"; }
trap cleanup EXIT

echo "== Checking your Mac"
[ -d "$BASE" ] || die "$BASE does not exist."
[ "$(uname -m)" = "arm64" ] || die "This installer is for Apple-silicon Macs (arm64). This Terminal reports: $(uname -m)."
FREE_KB="$(df -k "$BASE" | awk 'NR==2 {print $4}')"
[ "${FREE_KB:-0}" -ge 1500000 ] || die "About 1.5 GB of free space is needed. There is $((FREE_KB / 1024)) MB."
curl -fsI --max-time 15 https://github.com >/dev/null 2>&1 || die "No internet connection to github.com. Connect and try again."

mkdir -p "$KDIR" "$MDIR" "$DL" "$KDIR/uv-bin"

echo "== [1/5] Writing the voice helper the app calls"
cat > "$HELPER.tmp" <<'PYEOF'
#!/usr/bin/env python3
"""kokoro_speak.py <model.onnx> <voices.bin> <voice> <speed> <output.wav> <input.txt>

Called by Satchel. Reads the text file, speaks it with Kokoro, writes a WAV.
Errors go to stderr with a non-zero exit code so the app can show them.
"""
import sys


def main() -> int:
    if len(sys.argv) != 7:
        print("usage: kokoro_speak.py model voices voice speed output.wav input.txt", file=sys.stderr)
        return 2
    model, voices, voice, speed, out_path, in_path = sys.argv[1:]
    try:
        speed_value = min(2.0, max(0.5, float(speed)))
    except ValueError:
        print(f"invalid speed: {speed!r}", file=sys.stderr)
        return 2
    try:
        with open(in_path, encoding="utf-8") as handle:
            text = handle.read().strip()
    except OSError as error:
        print(f"cannot read text file: {error}", file=sys.stderr)
        return 3
    if not text:
        print("there is no text to speak", file=sys.stderr)
        return 3
    try:
        import soundfile
        from kokoro_onnx import Kokoro

        language = "en-gb" if voice[:1] == "b" else "en-us"
        engine = Kokoro(model, voices)
        samples, rate = engine.create(text, voice=voice, speed=speed_value, lang=language)
        soundfile.write(out_path, samples, rate)
    except Exception as error:  # report anything to the app instead of a bare crash
        print(f"{type(error).__name__}: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
PYEOF
mv -f "$HELPER.tmp" "$HELPER"

echo "== [2/5] Getting the Python manager (uv)"
if [ ! -x "$UV" ]; then
  curl -fL --retry 3 -o "$DL/uv.tar.gz" "$UV_URL" || die "Could not download uv."
  curl -fL --retry 3 -o "$DL/uv.sha256" "$UV_URL.sha256" || die "Could not download the uv checksum."
  WANT="$(awk '{print $1; exit}' "$DL/uv.sha256")"
  GOT="$(shasum -a 256 "$DL/uv.tar.gz" | awk '{print $1}')"
  [ -n "$WANT" ] && [ "$WANT" = "$GOT" ] || die "The uv download failed its checksum. Nothing was installed. Try again."
  tar -xzf "$DL/uv.tar.gz" -C "$DL" || die "Could not unpack uv."
  FOUND="$(find "$DL" -type f -name uv | head -n 1)"
  [ -n "$FOUND" ] || die "uv was not found inside its download."
  cp "$FOUND" "$UV" && chmod +x "$UV"
else
  echo "   already present"
fi

# Keep every uv file in the Satchel folder and ignore any Python already on the Mac
# (the Mac's own python3 triggers the Xcode licence prompt).
export UV_PYTHON_INSTALL_DIR="$KDIR/python"
export UV_PYTHON_BIN_DIR="$KDIR/uv-bin"
export UV_CACHE_DIR="$KDIR/.uvcache"
export UV_PYTHON_PREFERENCE="only-managed"
export UV_LINK_MODE="copy"
export UV_NO_CONFIG="1"

echo "== [3/5] Installing Python 3.12 and Kokoro (a few minutes)"
if "$VENV/bin/python" -c "import kokoro_onnx, soundfile" >/dev/null 2>&1; then
  echo "   already installed"
else
  rm -rf "$VENV"
  "$UV" venv --python 3.12 "$VENV" || die "Could not create the Python environment."
  "$UV" pip install --python "$VENV/bin/python" kokoro-onnx soundfile || die "Could not install the Kokoro packages."
fi

fetch() {  # url  destination  minimum-bytes
  local url="$1" dest="$2" min="$3"
  if [ -f "$dest" ] && [ "$(size_of "$dest")" -ge "$min" ]; then echo "   already present: $(basename "$dest")"; return 0; fi
  echo "   downloading $(basename "$dest")"
  curl -fL --retry 3 -o "$dest.part" "$url" || { rm -f "$dest.part"; die "Download failed: $url"; }
  [ "$(size_of "$dest.part")" -ge "$min" ] || { rm -f "$dest.part"; die "Download looks incomplete: $(basename "$dest")"; }
  mv -f "$dest.part" "$dest"
}

echo "== [4/5] Downloading the voice model (about 140 MB)"
fetch "$REL/kokoro-v1.0.int8.onnx" "$MODEL"  100000000
fetch "$REL/voices-v1.0.bin"        "$VOICES" 20000000

echo "== [5/5] Testing it: you should hear a British voice"
TESTTXT="$KDIR/install-test.txt"
TESTWAV="$KDIR/install-test.wav"
echo "Hello. This is your new Satchel voice, running entirely on this computer." > "$TESTTXT"
if ! "$VENV/bin/python" "$HELPER" "$MODEL" "$VOICES" bf_emma 1.0 "$TESTWAV" "$TESTTXT"; then
  rm -f "$TESTTXT" "$TESTWAV"
  die "The voice test failed. Copy the error lines above and send them to me."
fi
[ -s "$TESTWAV" ] || { rm -f "$TESTTXT" "$TESTWAV"; die "The test produced no audio."; }
if command -v afplay >/dev/null 2>&1; then afplay "$TESTWAV" || true; fi
rm -f "$TESTTXT" "$TESTWAV"

echo
echo "Done. The voice is installed."
"""#
}
