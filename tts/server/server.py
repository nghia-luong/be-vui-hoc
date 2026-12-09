"""Bé Vui Học voice server: Vietnamese female voices from VieNeu-TTS v3 Turbo (Apache-2.0), CPU only.

GET /health                 -> {"ok": true, "voices": [...], "default": "..."}
GET /tts?text=...&voice=...&speed=0.85 -> audio/mpeg (every phrase is cached on disk, so it is generated only once)

Environment:
  PORT           listen port (default 7860)
  VOICE          default voice (default "Ngọc Huyền")
  SPEED          default reading speed, 0.6-1.2 (default 0.85: a little slower than normal speech, for children)
  ALLOW_ORIGIN   CORS origin allowed to call the server (default "*")
  CACHE_DIR      where generated MP3s are kept (default /data/cache)
  WARM_FILE      optional text file, one phrase per line, generated in the background at start
  THREADS        ONNX CPU threads (default: engine default)
  PRECISION      fp32 (default, best quality) or int8 (faster, needs a CPU with VNNI)
"""
import hashlib, json, os, pathlib, subprocess, threading, time, unicodedata
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

import numpy as np
from vieneu import Vieneu

FEMALE = ["Ngọc Huyền", "Mai Anh", "Ngọc Linh", "Quỳnh Anh", "Trúc Ly", "Đoan Trang",
          "Ngọc Trân", "Kim Thanh", "Mỹ Duyên", "Thùy Dung", "Thục Đoan"]
PORT = int(os.environ.get("PORT", "7860"))
DEFAULT = os.environ.get("VOICE", "Ngọc Huyền")
ORIGIN = os.environ.get("ALLOW_ORIGIN", "*")
CACHE = pathlib.Path(os.environ.get("CACHE_DIR", "/data/cache"))
MAX_CHARS = 200
SPEED = float(os.environ.get("SPEED", "0.85"))
# rubberband keeps the voice natural when slowed down; atempo is the fallback
HAS_RB = b"rubberband" in subprocess.run(["ffmpeg", "-hide_banner", "-filters"], capture_output=True).stdout
CACHE.mkdir(parents=True, exist_ok=True)

kw = {"precision": os.environ.get("PRECISION", "fp32")}
if os.environ.get("THREADS"):
    kw["threads"] = int(os.environ["THREADS"])
print("Loading VieNeu-TTS v3 Turbo ...", flush=True)
TTS = Vieneu(**kw)
VOICES = [v for v in FEMALE if v in {n for _, n in TTS.list_preset_voices()}]
if DEFAULT not in VOICES:
    DEFAULT = VOICES[0]
LOCK = threading.Lock()      # one synthesis at a time: the ONNX engine already uses every core
INFLIGHT = {}                # key -> Event, so two requests for the same phrase share one synthesis


def clean(text):
    return " ".join(unicodedata.normalize("NFC", text).split())[:MAX_CHARS]


def mp3_path(text, voice, speed):
    return CACHE / (hashlib.sha1(f"{voice}\n{speed:.2f}\n{text}".encode()).hexdigest() + ".mp3")


def synth(text, voice, speed=SPEED):
    """Return the path of the cached MP3 for (text, voice), generating it if needed."""
    path = mp3_path(text, voice, speed)
    if path.exists():
        return path
    with LOCK:
        ev = INFLIGHT.get(path)
        owner = ev is None
        if owner:
            ev = INFLIGHT[path] = threading.Event()
    if not owner:
        ev.wait(120)
        return path if path.exists() else None
    try:
        with LOCK_SYNTH:
            if not path.exists():
                t0 = time.time()
                wav = np.asarray(TTS.infer(text, voice=voice), dtype=np.float32)
                pcm = (np.clip(wav, -1, 1) * 32767).astype("<i2").tobytes()
                tmp = path.with_suffix(".tmp")
                subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "s16le", "-ar", str(TTS.sample_rate),
                                "-ac", "1", "-i", "-", "-af", "silenceremove=start_periods=1:start_threshold=-50dB" + (
                                    "" if abs(speed - 1) < .01 else
                                    f",rubberband=tempo={speed:.2f}:pitchq=quality:formant=preserved" if HAS_RB else f",atempo={speed:.2f}"),
                                "-ar", "24000", "-b:a", "48k", "-f", "mp3", str(tmp)], input=pcm, check=True)
                tmp.replace(path)
                print(f"{time.time() - t0:5.2f}s  [{voice} x{speed:.2f}] {text}", flush=True)
        return path
    finally:
        with LOCK:
            INFLIGHT.pop(path, None)
        ev.set()


LOCK_SYNTH = threading.Lock()


def warm():
    f = os.environ.get("WARM_FILE")
    if not f or not os.path.exists(f):
        return
    for line in open(f, encoding="utf-8"):
        t = clean(line)
        if t:
            try:
                synth(t, DEFAULT)
            except Exception as e:
                print("warm failed:", t, e, flush=True)


class H(BaseHTTPRequestHandler):
    def head(self, code, ctype, extra=None):
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Access-Control-Allow-Origin", ORIGIN)
        for k, v in (extra or {}).items():
            self.send_header(k, v)
        self.end_headers()

    def do_OPTIONS(self):
        self.head(204, "text/plain", {"Access-Control-Allow-Methods": "GET", "Access-Control-Max-Age": "86400"})

    def do_GET(self):
        u = urlparse(self.path)
        q = parse_qs(u.query)
        if u.path in ("/", "/health"):
            body = json.dumps({"ok": True, "voices": VOICES, "default": DEFAULT, "speed": SPEED}, ensure_ascii=False).encode()
            self.head(200, "application/json; charset=utf-8", {"Cache-Control": "no-store"})
            return self.wfile.write(body)
        if u.path != "/tts":
            return self.head(404, "text/plain")
        text = clean(q.get("text", [""])[0])
        voice = q.get("voice", [DEFAULT])[0] or DEFAULT
        try:
            speed = round(min(1.2, max(0.6, float(q.get("speed", [SPEED])[0]))), 2)
        except ValueError:
            speed = SPEED
        if not text or voice not in VOICES:
            return self.head(400, "text/plain")
        try:
            path = synth(text, voice, speed)
        except Exception as e:
            print("synth failed:", text, e, flush=True)
            path = None
        if not path:
            return self.head(500, "text/plain")
        data = path.read_bytes()
        self.head(200, "audio/mpeg", {"Content-Length": str(len(data)), "Cache-Control": "public, max-age=31536000, immutable"})
        self.wfile.write(data)

    def log_message(self, *a):
        pass


if __name__ == "__main__":
    threading.Thread(target=warm, daemon=True).start()
    print(f"Ready on :{PORT}  voices={VOICES}  speed={SPEED}  rubberband={HAS_RB}", flush=True)
    ThreadingHTTPServer(("0.0.0.0", PORT), H).serve_forever()
