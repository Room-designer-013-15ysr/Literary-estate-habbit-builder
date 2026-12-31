"""Package openly licensed Poly Haven assets for the iPad app.

Downloads during the GitHub build, not on the iPad. CC0 assets, source links
recorded in SOURCES.txt. A failed download is a build error rather than a
silently substituted cartoon model.
"""
from pathlib import Path
from urllib.request import Request, urlopen
import json
import sys
import tempfile
import time
from pxr import Sdf, UsdUtils

OUT = Path(sys.argv[1]).resolve()
OUT.mkdir(parents=True, exist_ok=True)
MODELS = {
    "sofa": "Sofa_01",
    "chair": "GreenChair_01",
    "desk": "WoodenTable_01",
    "bookcase": "Shelf_01",
    "cabinet": "vintage_cabinet_01",
    "tea": "tea_set_01",
}
USER_AGENT = "LiteraryEstate/2.0 (personal noncommercial iPad habit game)"
def download(url):
    if not url.startswith("https://"):
        raise ValueError(f"Non-HTTPS asset URL: {url}")
    for attempt in range(3):
        try:
            with urlopen(Request(url, headers={"User-Agent": USER_AGENT}), timeout=75) as f:
                return f.read()
        except Exception:
            if attempt == 2:
                raise
            time.sleep(2 ** attempt)

def files(asset):
    return json.loads(download("https://api.polyhaven.com/files/" + asset))

def leaves(node, path=()):
    if not isinstance(node, dict):
        return
    if isinstance(node.get("url"), str):
        yield path, node
    else:
        for key, value in node.items():
            yield from leaves(value, path + (key,))

def choose(node, kind, extensions):
    choices = []
    for keys, leaf in leaves(node):
        ext = leaf["url"].split("?")[0].lower()
        if not ext.endswith(extensions):
            continue
        k = [x.lower() for x in keys]
        if kind not in k:
            continue
        rank = 0 if "2k" in k else 1 if "1k" in k else 2 if "4k" in k else 3
        choices.append((rank, len(k), leaf["url"], leaf))
    if not choices:
        raise ValueError(f"No {kind} file in asset metadata")
    return min(choices, key=lambda c: c[:3])[3]

def write_file(path, url):
    path.parent.mkdir(parents=True, exist_ok=True)
    data = download(url)
    if not data:
        raise ValueError(f"Empty file {url}")
    path.write_bytes(data)

def package(asset, alias):
    metadata = files(asset)
    chosen = choose(metadata, "usd", (".usd", ".usdc", ".usda", ".usdz"))
    if chosen["url"].lower().endswith(".usdz"):
        write_file(OUT / (alias + ".usdz"), chosen["url"])
        return
    with tempfile.TemporaryDirectory() as temp:
        # macOS may expose its temporary directory through /var, a symlink
        # to /private/var. Resolve BOTH sides of the containment comparison.
        root = Path(temp).resolve()
        model = root / chosen["url"].split("?")[0].rsplit("/", 1)[-1]
        write_file(model, chosen["url"])
        includes = chosen.get("include") or {}
        for relative, info in includes.items():
            dest = (model.parent / relative).resolve()
            if not dest.is_relative_to(root):
                raise ValueError(f"Unsafe dependency path: {relative}")
            url = info["url"] if isinstance(info, dict) else info
            write_file(dest, url)
        output = OUT / (alias + ".usdz")
        if not UsdUtils.CreateNewUsdzPackage(Sdf.AssetPath(str(model)), str(output)):
            raise RuntimeError(f"USDZ packaging failed for {asset}")
        if not output.is_file() or output.stat().st_size < 1024:
            raise RuntimeError(f"Missing or invalid USDZ: {asset}")
    print(f"Packaged {alias}: {asset}", flush=True)

for alias, asset in MODELS.items():
    package(asset, alias)
for alias, asset in {"wood_floor":"wood_floor","walnut":"black_walnut_veneer_01","plaster":"white_plaster_02"}.items():
    metadata=files(asset)
    texture=choose(metadata,"diff",(".jpg",".jpeg"))
    write_file(OUT / (alias + ".jpg"),texture["url"])
    try:
        normal=choose(metadata,"nor_gl",(".jpg",".jpeg",".png"))
        suffix=normal["url"].split("?")[0].rsplit(".",1)[-1]
        write_file(OUT / (alias + "_normal." + suffix),normal["url"])
    except Exception as exc:
        print(f"Optional normal map unavailable: {asset}: {exc}")
    print(f"Packaged photographed surface {asset}",flush=True)
(OUT / "SOURCES.txt").write_text(
    "Poly Haven assets — Creative Commons CC0\nhttps://polyhaven.com/license\n" +
    "\n".join(f"{alias}: https://polyhaven.com/a/{asset}" for alias, asset in MODELS.items()) +
    "\nwood floor: https://polyhaven.com/a/wood_floor\nwalnut: https://polyhaven.com/a/black_walnut_veneer_01\nplaster: https://polyhaven.com/a/white_plaster_02\n",
    encoding="utf-8",
)
