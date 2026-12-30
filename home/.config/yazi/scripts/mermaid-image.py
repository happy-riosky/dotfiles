#!/usr/bin/env python3
import base64
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import zlib
from pathlib import Path


def create_local_preview(source, directory):
    data = Path(os.environ.get('XDG_DATA_HOME') or Path.home() / '.local/share')
    bundle = data / 'yazi/mermaid-image/node_modules/mermaid/dist/mermaid.min.js'
    if not bundle.is_file():
        raise RuntimeError('The local Mermaid browser bundle is not installed; see docs/yazi.md.')
    assets = Path(__file__).resolve().parent
    template = (assets / 'mermaid-preview.html').read_text(encoding='utf-8')
    code = base64.b64encode(source.read_text(encoding='utf-8').encode('utf-8')).decode('ascii')
    shutil.copyfile(bundle, directory / 'mermaid.min.js')
    shutil.copyfile(assets / 'mermaid-preview.js', directory / 'preview.js')
    page = directory / 'preview.html'
    page.write_text(template.replace('{{source}}', code), encoding='utf-8')
    return page


def preview_directory():
    cache = Path(os.environ.get('XDG_CACHE_HOME') or Path.home() / '.cache') / 'yazi/mermaid-preview'
    cache.mkdir(mode=0o700, parents=True, exist_ok=True)
    # The browser can still be loading when Yazi resumes; expire old previews on later launches.
    cutoff = time.time() - 24 * 60 * 60
    for entry in cache.glob('preview-*'):
        try:
            if not entry.is_symlink() and entry.is_dir() and entry.stat().st_mtime < cutoff:
                shutil.rmtree(entry)
        except FileNotFoundError:
            pass
    return Path(tempfile.mkdtemp(prefix='preview-', dir=cache))


def pause(message):
    if sys.stdin.isatty():
        try:
            input(message)
        except EOFError:
            pass


def open_browser(url):
    opener = (['bash', str(Path(__file__).with_name('open-browser.sh'))]
              if sys.platform == 'darwin' else ['xdg-open'])
    try:
        subprocess.run([*opener, url], check=True)
    except subprocess.CalledProcessError as error:
        raise RuntimeError('Could not open the Mermaid preview in the browser.') from error


def mermaid_live_url(source):
    # Live's `pako` format is zlib-wrapped DEFLATE, then unpadded base64url.
    state = {'code': source.read_text(encoding='utf-8'), 'mermaid': json.dumps({'theme': 'default'}),
             'rough': False, 'panZoom': True}
    data = json.dumps(state, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
    fragment = base64.urlsafe_b64encode(zlib.compress(data, 9)).decode('ascii').rstrip('=')
    return f'https://mermaid.live/view#pako:{fragment}'


def main():
    if len(sys.argv) < 2:
        raise RuntimeError('Select a Mermaid .mmd file.')
    source = Path(sys.argv[-1]).absolute()
    if source.suffix.lower() != '.mmd' or not source.is_file():
        raise RuntimeError('Select a Mermaid .mmd file.')
    if sys.argv[1] == '--live':
        open_browser(mermaid_live_url(source))
        return
    directory = preview_directory()
    try:
        open_browser(create_local_preview(source, directory).as_uri())
    except (OSError, RuntimeError, UnicodeError):
        shutil.rmtree(directory)
        raise


if __name__ == '__main__':
    try:
        main()
    except KeyboardInterrupt:
        sys.exit(130)
    except (OSError, RuntimeError, UnicodeError, subprocess.CalledProcessError) as error:
        print(f'Mermaid: {error}', file=sys.stderr)
        pause('Press Enter to close. ')
        sys.exit(1)
