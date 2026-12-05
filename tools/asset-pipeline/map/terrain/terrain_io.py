"""Lossless I/O helpers for terrain binary rasters and biome texture slices.

Binary rasters (`biome.bin`, `coast.bin`, `elev.bin`, `relief.bin`, `river.bin`,
`temp.bin`) are stored as RFC 1952 gzip-compressed little-endian arrays on disk
and auto-decompressed transparently on read, while remaining backwards-compatible
with raw uncompressed `.bin` files.
"""
import gzip
import os

import numpy as np
from PIL import Image

GZIP_MAGIC = b"\x1f\x8b"


def read_bin(path, dtype, shape=None):
    """Read a raw or gzip-compressed binary raster as a writable NumPy array."""
    with open(path, "rb") as f:
        raw = f.read()
    if raw[:2] == GZIP_MAGIC:
        raw = gzip.decompress(raw)
    arr = np.frombuffer(raw, dtype=dtype).copy()
    return arr.reshape(shape) if shape is not None else arr


def write_bin(path, arr, compress=True):
    """Write a NumPy array as a deterministic gzip-compressed (or raw) binary raster."""
    raw = np.ascontiguousarray(arr).tobytes()
    payload = gzip.compress(raw, compresslevel=9, mtime=0) if compress else raw
    with open(path, "wb") as f:
        f.write(payload)


def read_biome_slice(terrain_dir, index, side=1024):
    """Load biome texture slice `index` from `biome_XX.png` or slice `biomes_array.png`."""
    single = os.path.join(terrain_dir, "biome_%02d.png" % index)
    if os.path.exists(single):
        return Image.open(single).convert("RGB").resize((side, side))
    arr_path = os.path.join(terrain_dir, "biomes_array.png")
    if os.path.exists(arr_path):
        with Image.open(arr_path) as sheet:
            y0 = index * side
            if y0 + side <= sheet.height:
                return sheet.crop((0, y0, sheet.width, y0 + side)).convert("RGB").resize((side, side))
    return None
