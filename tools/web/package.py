"""Bundle a single-threaded Godot 4.8 Web export as one offline HTML document."""
import base64
import gzip
import html
import json
import re
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
WEB = ROOT / 'build/web'
OUT = ROOT / 'build/release/Krokhi.html'


def get(suffix):
    return (WEB / ('Krokhi.' + suffix)).read_bytes()


def encoded(suffix):
    return base64.b64encode(gzip.compress(get(suffix), compresslevel=6, mtime=0)).decode('ascii')


def bundle():
    source = get('html').decode()
    assert 'GODOT_THREADS_ENABLED = false' in source
    config = json.loads(re.search(r'const GODOT_CONFIG = (.*);', source)[1])
    assert config['executable'] == 'Krokhi' and not config.get('serviceWorker')
    # Use in-memory files instead of network fetches. A file:// page has no server.
    loader = get('js').decode()
    for old, new in [
        ('if("serviceWorker"in navigator){', 'if(location.protocol !== "file:" && "serviceWorker"in navigator){'),
        ('preloader.loadPromise(`${loadPath}.wasm`, size, true)', "Promise.resolve(new Response(localGame.wasm))"),
        ('this.preloadFile(pack, pack)', 'this.preloadFile(localGame.pack, pack)'),
        ('return `${loadPath}.audio.worklet.js`;', 'return localGame.audio;'),
        ('return `${loadPath}.audio.position.worklet.js`;', 'return localGame.pos;'),
    ]:
        if loader.count(old) != 1:
            raise RuntimeError('Unexpected Godot loader: ' + old)
        loader = loader.replace(old, new)
    licenses = '\n\n'.join(p.name+'\n'+p.read_text() for p in sorted((ROOT/'licenses').glob('*.txt')))
    values = {
        'CONFIG': json.dumps(config), 'ENGINE': loader, 'LICENSES': html.escape(licenses),
        'AUDIO': json.dumps(get('audio.worklet.js').decode()),
        'POS': json.dumps(get('audio.position.worklet.js').decode()),
        'ICON': base64.b64encode(get('png')).decode(), 'WASM': encoded('wasm'), 'PACK': encoded('pck')
    }
    shell = (HERE/'shell.html').read_text()
    assert all('</script' not in value.lower() for value in values.values())
    result = re.sub(r'@@(\w+)@@', lambda match: values[match[1]], shell)
    OUT.parent.mkdir(exist_ok=True, parents=True)
    OUT.write_text(result, encoding='utf-8')
    print(OUT.name, OUT.stat().st_size, 'bytes')


if __name__ == '__main__':
    bundle()
