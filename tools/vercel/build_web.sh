#!/usr/bin/env bash
set -euo pipefail

# Automated Godot 4.8-stable single-threaded WebGL2 export script for Vercel CI.
# Fetches the Godot headless Linux binary and ONLY the Web export templates via HTTP Range.

GODOT_VER="4.8-stable"
GODOT_DIR_VER="4.8.stable"
CACHE_DIR="${PWD}/.vercel_godot_cache"
GODOT_BIN="${CACHE_DIR}/Godot_v${GODOT_VER}_linux.x86_64"
TMPL_DIR="${HOME}/.local/share/godot/export_templates/${GODOT_DIR_VER}"

mkdir -p "${CACHE_DIR}" "${TMPL_DIR}" builds/web

if [ ! -x "${GODOT_BIN}" ]; then
  echo "[Vercel] Downloading Godot ${GODOT_VER} Linux x86_64..."
  curl -fsSL -o "${CACHE_DIR}/godot.zip" \
    "https://github.com/godotengine/godot/releases/download/${GODOT_VER}/Godot_v${GODOT_VER}_linux.x86_64.zip"
  python3 -c "import zipfile; zipfile.ZipFile('${CACHE_DIR}/godot.zip').extractall('${CACHE_DIR}')"
  chmod +x "${GODOT_BIN}"
  rm -f "${CACHE_DIR}/godot.zip"
fi

if [ ! -f "${TMPL_DIR}/web_nothreads_release.zip" ]; then
  echo "[Vercel] Streaming Godot ${GODOT_VER} Web export templates via HTTP Range..."
  python3 - <<'PY'
import urllib.request, zipfile
from pathlib import Path

url = "https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_export_templates.tpz"
out_dir = Path.home() / ".local/share/godot/export_templates/4.8.stable"
out_dir.mkdir(parents=True, exist_ok=True)

# Resolve final redirect URL once
req = urllib.request.Request(url, method="HEAD", headers={"User-Agent": "Mozilla/5.0"})
with urllib.request.urlopen(req, timeout=30) as resp:
    final_url = resp.geturl()
    total_size = int(resp.headers["Content-Length"])

class HttpRangeReader:
    def __init__(self, u, size):
        self.url = u
        self.size = size
        self.pos = 0
        self.cache_start = -1
        self.cache = b""
    def seekable(self): return True
    def readable(self): return True
    def tell(self): return self.pos
    def seek(self, offset, whence=0):
        if whence == 0: self.pos = offset
        elif whence == 1: self.pos += offset
        elif whence == 2: self.pos = self.size + offset
        return self.pos
    def read(self, n=-1):
        if n == 0 or self.pos >= self.size: return b""
        if n < 0: n = self.size - self.pos
        if self.cache_start >= 0 and self.cache_start <= self.pos and self.pos + n <= self.cache_start + len(self.cache):
            off = self.pos - self.cache_start
            self.pos += n
            return self.cache[off:off+n]
        fetch_n = max(n, 256 * 1024)
        end = min(self.size - 1, self.pos + fetch_n - 1)
        r = urllib.request.Request(self.url, headers={"Range": f"bytes={self.pos}-{end}", "User-Agent": "Mozilla/5.0"})
        with urllib.request.urlopen(r, timeout=120) as resp:
            chunk = resp.read()
        self.cache_start = self.pos
        self.cache = chunk
        take = chunk[:n]
        self.pos += len(take)
        return take

with zipfile.ZipFile(HttpRangeReader(final_url, total_size)) as zf:
    for name in ("templates/version.txt", "templates/web_nothreads_release.zip", "templates/web_nothreads_debug.zip"):
        dest = out_dir / Path(name).name
        with zf.open(name) as src, open(dest, "wb") as dst:
            while True:
                buf = src.read(1024 * 1024)
                if not buf: break
                dst.write(buf)
        print(f"  Extracted {dest.name} ({dest.stat().st_size / 1e6:.1f} MB)")
PY
fi

echo "[Vercel] Importing Godot project metadata..."
"${GODOT_BIN}" --headless --path game --import || true

echo "[Vercel] Exporting WebGL2 build to builds/web/ ..."
"${GODOT_BIN}" --headless --path game --export-release "Web" ../builds/web/index.html

echo "[Vercel] Installing PWA manifest, service worker, and icons..."
cp game/web/manifest.webmanifest builds/web/manifest.webmanifest
cp game/web/sw.js builds/web/sw.js
cp game/assets/icon.png builds/web/icon-192.png
python3 - <<'PY'
from pathlib import Path
import shutil
src = Path("game/assets/icon.png")
dst = Path("builds/web/icon-512.png")
try:
    from PIL import Image
    with Image.open(src) as im:
        im.resize((512, 512), Image.LANCZOS).save(dst, format="PNG")
except Exception:
    shutil.copyfile(src, dst)
PY

echo "[Vercel] Installing Super Owner 3D Studio (/admin.html)..."
cp tools/web/admin.html builds/web/admin.html
mkdir -p builds/web/admin/data
cp -r tools/web/admin/. builds/web/admin/
cp game/data/minimap_roads.json builds/web/admin/data/minimap_roads.json
cp game/data/landmarks.json builds/web/admin/data/landmarks.json

echo "[Vercel] Build complete:"
ls -lh builds/web/
