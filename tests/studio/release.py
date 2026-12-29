"""Read the pinned release used to prepare and validate separate Studio copies."""
import hashlib
from pathlib import Path
import runpy


def release_bytes():
    root = Path(__file__).resolve().parents[2]
    settings = runpy.run_path(str(root / 'tools' / 'build.py'))
    data = settings['PLACE'].read_bytes()
    if hashlib.sha256(data).hexdigest() != settings['RELEASE_SHA256']:
        raise ValueError('The place does not match the release in tools/build.py')
    return data
