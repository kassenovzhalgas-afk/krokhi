"""Build an importable Godot project ZIP from the tracked game files."""
import hashlib
import subprocess
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / 'build' / 'project' / 'Krokhi-Godot-4.8.zip'


def project_files():
    tracked = subprocess.check_output(
        ['git', 'ls-files', '-z', '--', 'game', 'licenses'], cwd=ROOT
    ).decode('utf-8').split('\0')
    for name in sorted(tracked):
        if not name or name.startswith('game/tools/'):
            continue
        src = ROOT / name
        dst = src.relative_to(ROOT / 'game' if name.startswith('game/') else ROOT)
        if src.is_symlink() or not src.is_file() or any(p.startswith('.') for p in dst.parts):
            raise ValueError(name)
        if src.suffix.lower() not in {
            '.cfg', '.gd', '.gdshader', '.glb', '.godot', '.html', '.import', '.json',
            '.png', '.svg', '.tscn', '.ttf', '.txt', '.uid', '.wav', '.ogg', '.woff2',
        }:
            raise ValueError(name)
        yield dst.as_posix(), src


def main():
    files = dict(project_files())
    required = {'project.godot', 'scenes/main.tscn', 'licenses/godot-license.txt'}
    if not required <= files.keys() or len({f.casefold() for f in files}) != len(files):
        raise ValueError('Incomplete project or ambiguous filenames')
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    with ZipFile(OUTPUT, 'w') as archive:
        for name, src in files.items():
            entry = ZipInfo(name)
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, src.read_bytes(), compress_type=ZIP_DEFLATED)
    with ZipFile(OUTPUT) as archive:
        for name, src in files.items():
            if archive.read(name) != src.read_bytes():
                raise ValueError(name)
    digest = hashlib.sha256(OUTPUT.read_bytes()).hexdigest()
    OUTPUT.with_suffix('.zip.sha256').write_bytes(f'{digest}  {OUTPUT.name}\n'.encode())
    print(OUTPUT, len(files), 'files', OUTPUT.stat().st_size, 'bytes', digest)


if __name__ == '__main__':
    main()
