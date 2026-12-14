"""Build the installable ZIP and test the exact files extracted from it."""

import argparse
import os
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

from lupa.lua51 import LuaRuntime


ROOT = Path(__file__).resolve().parents[1]
ADDON = "CraftingWorkshop"
TOC = ADDON + ".toc"


def package_files():
    modules = []
    for line in (ROOT / TOC).read_text(encoding="utf-8-sig").splitlines():
        line = line.strip().replace("\\", "/")
        if not line or line.startswith("#"):
            continue
        path = Path(line)
        if path.is_absolute() or ".." in path.parts or path.suffix != ".lua":
            raise ValueError(f"Unsupported manifest entry: {line}")
        modules.append(path)
    expected = set(ROOT.glob("*.lua")) | set((ROOT / "Data").glob("*.lua"))
    if not modules or len(set(modules)) != len(modules) or {ROOT / p for p in modules} != expected:
        raise ValueError("Check the TOC for duplicate, missing or unlisted Lua files.")
    return [ROOT / name for name in (TOC, "LICENSE", "README.txt", "CHANGELOG.txt", *modules)]


def build(destination):
    files = package_files()
    tests = sorted(p for p in Path("tests").glob("*.lua") if p.name not in {"client.lua", "ui-sample.lua"})
    if not tests:
        raise ValueError("Missing Lua tests.")
    destination.mkdir(parents=True, exist_ok=True)
    target = destination / (ADDON + ".zip")
    with TemporaryDirectory(dir=destination) as scratch:
        archive = Path(scratch) / target.name
        with ZipFile(archive, "w") as package:
            for path in files:
                name = ADDON + "/" + path.relative_to(ROOT).as_posix()
                entry = ZipInfo(name)
                entry.external_attr = 0o100644 << 16
                package.writestr(entry, path.read_bytes(), compress_type=ZIP_DEFLATED, compresslevel=9)
        with ZipFile(archive) as package:
            package.extractall(scratch)
        folder = Path(scratch) / ADDON
        for test in tests:
            lua = LuaRuntime(unpack_returned_tuples=True)
            lua.globals().arg = lua.table_from({0: test.as_posix(), 1: folder.as_posix() + "/"})
            lua.execute("dofile(arg[0]); io.flush()")
        archive.replace(target)
    print(f"{len(tests)} Lua 5.1 suites passed on {len(files)} packaged files. Wrote {target}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output_directory", type=Path)
    output = parser.parse_args().output_directory.resolve()
    os.chdir(ROOT)
    build(output)
