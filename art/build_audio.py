"""Пересборка оригинальной фонограммы «Крох» без исходных сэмплов.
python3 -m pip install numpy scipy soundfile
python3 art/build_audio.py
"""
import os
from pathlib import Path
import subprocess
import sys

import numpy as np
import soundfile as sf

ART = Path(__file__).resolve().parent
DEST = ART.parent / "game/assets/audio"
LOOPS = {"train_chug", "zip_whirr", "car_engine", "cartoon", "hover_hum", "toy_motor", "hydraulic"}


def verify():
    keys = set()
    for path in sorted(DEST.glob("*")):
        if path.suffix not in (".wav", ".ogg"):
            continue
        assert path.stem not in keys, f"Повтор ключа {path}"
        keys.add(path.stem)
        samples, sr = sf.read(path, always_2d=True, dtype="float32")
        assert sr == 44100 and len(samples) > 0.045 * sr, path
        assert np.isfinite(samples).all() and .002 < np.max(np.abs(samples)) < .94, path
        if path.suffix == ".ogg" or path.stem in LOOPS:
            seam = np.abs(samples[0] - samples[-1]).max()
            assert seam < np.quantile(np.abs(np.diff(samples, axis=0)), .999), path
        else:
            assert np.max(np.abs(samples[[0, -1]])) < .0002, path
    assert LOOPS <= keys
    print(f"Проверено звуковых ресурсов: {len(keys)}")


if __name__ == "__main__":
    if "--verify" not in sys.argv:
        env = dict(os.environ, OPENBLAS_NUM_THREADS="1")
        for part in ["world", "repairs", "cinema", "score", "scenes"]:
            subprocess.run([sys.executable, str(ART / "audio" / f"{part}.py")],
                           check=True, env=env)
    verify()
