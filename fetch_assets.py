"""Package openly licensed Poly Haven assets for the iPad app.

Downloads during the GitHub build, not on the iPad. CC0 assets, source links
recorded in SOURCES.txt. A failed download is a build error rather than a
silently substituted cartoon model.
"""
from pathlib import Path
from urllib.request import Request, urlopen
from urllib.error import HTTPError
from urllib.parse import unquote, urljoin, urlsplit
import re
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
        except HTTPError as exc:
            if exc.code in (400, 403, 404, 410) or attempt == 2:
                raise
            time.sleep(2 ** attempt)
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

def all_urls(node):
    """Include nested dependency entries as well as top-level file entries."""
    if isinstance(node, dict):
        if isinstance(node.get("url"), str):
            yield node["url"]
        for value in node.values():
            yield from all_urls(value)
    elif isinstance(node, str) and node.startswith("https://"):
        yield node
    elif isinstance(node, (list, tuple)):
        for value in node:
            yield from all_urls(value)

def basename(url):
    return unquote(urlsplit(url).path.rsplit("/", 1)[-1])

def normalized_filename(name):
    # Older USD exports reference long channel names, whereas the CDN
    # may use shorter names for the very same authored material maps.
    tokens = {
        "roughness": "rough", "metalness": "metal", "metallic": "metal",
        "diffuse": "diff", "albedo": "diff", "basecolor": "diff",
        "normal": "nor", "opacity": "alpha",
    }
    return re.sub(r"[a-z]+", lambda m: tokens.get(m.group(), m.group()), name.lower())

def candidate_urls(filename, metadata, main_url, includes):
    candidates = list(dict.fromkeys(all_urls(metadata)))
    exact = filename.lower()
    normalized = normalized_filename(filename)
    result = [u for u in candidates if basename(u).lower() == exact]
    result += [u for u in candidates if normalized_filename(basename(u)) == normalized]
    # If an older USD listing omitted a map, derive the texture directory
    # from the sibling maps published for this same model and resolution.
    variants = [filename, re.sub(r"roughness", "rough", filename, flags=re.I),
                re.sub(r"metalness|metallic", "metal", filename, flags=re.I)]
    for source in list(all_urls(includes)):
        for variant in variants:
            result.append(urljoin(source, variant))
    for variant in variants:
        result.append(urljoin(main_url, "textures/" + variant))
    return list(dict.fromkeys(result))

def safe_path(root, parent, relative):
    dest = (parent / relative).resolve()
    if not dest.is_relative_to(root):
        raise ValueError(f"Unsafe dependency path: {relative}")
    return dest

def retrieve_dependency(root, model, missing, metadata, main_url, includes):
    dest = safe_path(root, model.parent, str(missing))
    if dest.is_file() and dest.stat().st_size:
        return
    errors = []
    for url in candidate_urls(dest.name, metadata, main_url, includes):
        try:
            write_file(dest, url)
            print(f"Restored referenced texture {dest.name} from {basename(url)}", flush=True)
            return
        except Exception as exc:
            errors.append(f"{basename(url)}: {exc}")
    raise RuntimeError(f"Missing authored USD dependency {missing}: " + "; ".join(errors[-4:]))

def package(asset, alias):
    metadata = files(asset)
    chosen = choose(metadata, "usd", (".usd", ".usdc", ".usda", ".usdz"))
    if chosen["url"].lower().endswith(".usdz"):
        write_file(OUT / (alias + ".usdz"), chosen["url"])
        return
    with tempfile.TemporaryDirectory() as temp:
        root = Path(temp).resolve()
        model = root / basename(chosen["url"])
        write_file(model, chosen["url"])
        includes = chosen.get("include") or {}
        for relative, info in includes.items():
            dest = safe_path(root, model.parent, relative)
            url = info["url"] if isinstance(info, dict) else info
            write_file(dest, url)
        # The API include list is not necessarily complete. Ask OpenUSD
        # for the actual unresolved asset references in the downloaded model.
        for attempt in range(6):
            layers, resolved, missing = UsdUtils.ComputeAllDependencies(Sdf.AssetPath(str(model)))
            if not missing:
                break
            print(f"{asset}: resolving {len(missing)} omitted dependencies", flush=True)
            for reference in sorted(set(str(m) for m in missing)):
                retrieve_dependency(root, model, reference, metadata, chosen["url"], includes)
        else:
            raise RuntimeError(f"Unresolved USD dependencies after six passes: {asset}: {missing}")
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
