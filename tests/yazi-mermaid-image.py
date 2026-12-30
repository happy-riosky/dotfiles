import base64
import json
import os
import re
import runpy
import tempfile
import unittest
import zlib
from pathlib import Path
from unittest.mock import patch
from urllib.parse import unquote, urlparse


viewer = runpy.run_path(str(Path(__file__).resolve().parents[1] /
                            'home/.config/yazi/scripts/mermaid-image.py'))


class MermaidImageTest(unittest.TestCase):
    def test_local_viewer_loads_original_source_and_bundle_without_pre_rendering(self):
        run = viewer['main'].__globals__
        opened = []

        def browser(location):
            url = urlparse(location)
            self.assertEqual(url.scheme, 'file')
            opened.append(Path(unquote(url.path)))
            self.assertEqual(opened[0].suffix, '.html')
            page = opened[0].read_text()
            self.assertIn('src="mermaid.min.js"', page)
            self.assertEqual(opened[0].with_name('mermaid.min.js').read_text(), 'local bundle')
            self.assertTrue(opened[0].with_name('preview.js').is_file())
            data = re.search(r'data-source="([^"]+)"', page)[1]
            self.assertEqual(base64.b64decode(data).decode('utf-8'), code)
            self.assertNotIn('</script><script>', page)
            self.assertEqual(list(opened[0].parent.glob('*.svg')), [])

        with tempfile.TemporaryDirectory() as tmp:
            source = Path(tmp) / 'a & b.mmd'
            code = 'flowchart TD\n  A["中文 </script><script>"] --> B\n'
            source.write_text(code, encoding='utf-8')
            data = Path(tmp) / 'data'
            bundle = data / 'yazi/mermaid-image/node_modules/mermaid/dist/mermaid.min.js'
            bundle.parent.mkdir(parents=True)
            bundle.write_text('local bundle')
            with patch.dict(run, open_browser=browser,
                            pause=lambda _: self.fail('local preview should not wait for Enter')), \
                 patch.dict(run['os'].environ, XDG_DATA_HOME=str(data), XDG_CACHE_HOME=tmp), \
                 patch.object(run['sys'], 'argv', ['mermaid-image.py', str(source)]), \
                 patch.object(run['subprocess'], 'run') as command:
                viewer['main']()
            self.assertTrue(opened[0].exists(), 'browser must be able to load after Yazi resumes')
        command.assert_not_called()
        self.assertEqual(len(opened), 1)

    def test_preview_cache_expires_old_previews_only(self):
        run = viewer['preview_directory'].__globals__
        with tempfile.TemporaryDirectory() as tmp:
            with patch.dict(run['os'].environ, XDG_CACHE_HOME=tmp):
                old = viewer['preview_directory']()
                newest = viewer['preview_directory']()
                unrelated = old.with_name('keep')
                unrelated.mkdir()
                for path in (old, unrelated):
                    os.utime(path, (1, 1))
                viewer['preview_directory']()
            self.assertFalse(old.exists())
            self.assertTrue(newest.exists() and unrelated.exists())

    def test_mermaid_live_encodes_source_without_a_palette_override(self):
        run = viewer['main'].__globals__
        opened = []
        code = 'flowchart TD\n  A[中文 & emoji 🎨] --> B\n'
        with tempfile.TemporaryDirectory() as tmp:
            source = Path(tmp) / 'a & b.mmd'
            source.write_text(code, encoding='utf-8')
            with patch.dict(run, open_browser=opened.append), \
                 patch.object(run['sys'], 'argv', ['mermaid-image.py', '--live', str(source)]), \
                 patch.object(run['subprocess'], 'run') as call:
                viewer['main']()
        call.assert_not_called()
        self.assertEqual(len(opened), 1)
        url = urlparse(opened[0])
        self.assertEqual((url.scheme, url.netloc, url.path, url.query), ('https', 'mermaid.live', '/view', ''))
        kind, state = url.fragment.split(':', 1)
        self.assertEqual(kind, 'pako')
        state += '=' * (-len(state) % 4)
        data = json.loads(zlib.decompress(base64.urlsafe_b64decode(state)))
        self.assertEqual(data['code'], code)
        self.assertEqual(json.loads(data['mermaid']), {'theme': 'default'})


if __name__ == '__main__':
    unittest.main()
