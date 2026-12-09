"""Generate one short sample per female VieNeu-TTS v3 Turbo preset voice, so a parent can pick one."""
import pathlib, subprocess, sys
from vieneu import Vieneu

FEMALE = ["Mai Anh", "Ngọc Huyền", "Ngọc Linh", "Quỳnh Anh", "Trúc Ly", "Đoan Trang",
          "Ngọc Trân", "Kim Thanh", "Mỹ Duyên", "Thùy Dung", "Thục Đoan"]
TEXT = "Chào con! Đây là chữ a. Con đọc theo cô nhé. Hoan hô, con giỏi lắm!"

out = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "samples")
out.mkdir(parents=True, exist_ok=True)
tts = Vieneu()
names = {v[1] if isinstance(v, tuple) else v for v in tts.list_preset_voices()}
for d, n in tts.list_preset_voices(): print("VOICE", d)
for i, name in enumerate(FEMALE, 1):
    if name not in names:
        print("skip (not found):", name)
        continue
    wav = out / f"{i:02d}.wav"
    tts.save(tts.infer(TEXT, voice=name), wav)
    mp3 = out / f"{i:02d}-{name}.mp3"
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", str(wav), "-ac", "1", "-b:a", "64k", str(mp3)], check=True)
    wav.unlink()
    print("ok", mp3)
