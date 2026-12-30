#!/usr/bin/env python3
"""Read-only ABI dependency/16 KiB PT_LOAD audit, not Android runtime proof."""
import argparse
from collections import deque
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import zlib

PAGE = 16384
MACHINES = {
    "arm64-v8a": r"\bAArch64\b",
    "x86_64": r"\b(?:X86-64|x86-64|AMD x86-64)\b",
}
SAFE_NAME = re.compile(r"lib[A-Za-z0-9_.+-]+\.so(?:\.\d+)*\Z")

def readelf(tool, *args):
    return subprocess.run([str(tool), *map(str, args)], check=True,
                          text=True, capture_output=True).stdout

def inspect_elf(tool, path, abi):
    header = readelf(tool, "-h", "-W", path)
    if not re.search(r"^\s*Class:\s+ELF64\b", header, re.M):
        raise ValueError(f"{path.name}: expected ELF64")
    if not re.search(r"^\s*Type:\s+DYN\b", header, re.M):
        raise ValueError(f"{path.name}: expected shared object")
    machine = re.search(r"^\s*Machine:\s+(.+)$", header, re.M)
    if not machine or not re.search(MACHINES[abi], machine.group(1)):
        raise ValueError(f"{path.name}: wrong architecture ({machine.group(1) if machine else 'missing'})")
    phdrs = readelf(tool, "-l", "-W", path)
    loads = [line.split() for line in phdrs.splitlines() if re.match(r"^\s*LOAD\s+", line)]
    if not loads:
        raise ValueError(f"{path.name}: no LOAD segments")
    for row in loads:
        offset, vaddr, align = int(row[1], 16), int(row[2], 16), int(row[-1], 16)
        if align < PAGE or align & (align - 1) or (offset - vaddr) % PAGE:
            raise ValueError(f"{path.name}: LOAD not 16 KiB compatible: {' '.join(row)}")
    dynamic = readelf(tool, "-d", "-W", path)
    # Android API 24+ supports a RUNPATH relative to the loaded library.
    # Permit only the same directory; absolute, parent, empty and legacy
    # RPATH entries cannot silently satisfy the closure.
    for kind, value in re.findall(r"\((RPATH|RUNPATH)\).*?\[([^\]]*)\]", dynamic):
        if kind != "RUNPATH" or value not in {"$ORIGIN", "${ORIGIN}"}:
            raise ValueError(f"{path.name}: unexpected runtime search path {kind}={value!r}")
    needed = re.findall(r"\(NEEDED\).*?\[([^\]]+)\]", dynamic)
    sonames = re.findall(r"\(SONAME\).*?\[([^\]]+)\]", dynamic)
    if len(sonames) != 1 or sonames[0] != path.name:
        raise ValueError(f"{path.name}: missing or mismatched SONAME {sonames}")
    for name in needed:
        if not SAFE_NAME.fullmatch(name):
            raise ValueError(f"{path.name}: unsupported dependency {name!r}")
    return needed

def audit(tool, abi, roots, runtime_dirs, platform_dir):
    roots = [p.resolve(strict=True) for p in roots]
    runtime_dirs = [d.resolve(strict=True) for d in runtime_dirs]
    platform_dir = platform_dir.resolve(strict=True)
    by_name = {}
    for path in roots:
        if path.name in by_name and by_name[path.name] != path:
            raise ValueError(f"duplicate root {path.name}")
        by_name[path.name] = path
    seen = set()
    supplied = set()
    queue = deque(roots)
    while queue:
        path = queue.popleft()
        if path in seen:
            continue
        seen.add(path)
        for name in inspect_elf(tool, path, abi):
            # Only a matching API-level NDK stub proves a platform dependency.
            # The C++ runtime is always supplied by the application, never the OS.
            if name != "libc++_shared.so" and (platform_dir / name).is_file():
                supplied.add(name)
                continue
            if name in by_name:
                continue
            candidates = set()
            for directory in runtime_dirs:
                candidate = directory / name
                if not candidate.is_file():
                    continue
                resolved = candidate.resolve(strict=True)
                if not resolved.is_relative_to(directory) or resolved.name != name:
                    raise ValueError(f"runtime symlink escapes root or SONAME: {name}")
                candidates.add(resolved)
            if len(candidates) != 1:
                raise ValueError(f"{path.name}: {name} unresolved or ambiguous ({len(candidates)} candidates)")
            resolved = candidates.pop()
            by_name[name] = resolved
            queue.append(resolved)
    return dict(sorted(by_name.items())), sorted(supplied)

def estimate_release_size(tool, strip_tool, abi, bundled, platform_dir):
    """Measure temporary debug-stripped copies; never modify or publish inputs."""
    raw = sum(p.stat().st_size for p in bundled.values())
    stripped = compressed = 0
    with tempfile.TemporaryDirectory(prefix="puzzle-elf-size-") as scratch:
        dest = Path(scratch)
        for name, source in bundled.items():
            target = dest / name
            shutil.copyfile(source, target)
            subprocess.run([str(strip_tool), "--strip-debug", str(target)], check=True,
                           capture_output=True, text=True)
            if inspect_elf(tool, source, abi) != inspect_elf(tool, target, abi):
                raise ValueError(f"{name}: dependency list changed after stripping")
            if readelf(tool, "--dyn-syms", "-W", source) != readelf(tool, "--dyn-syms", "-W", target):
                raise ValueError(f"{name}: dynamic symbols changed after stripping")
            stripped += target.stat().st_size
            # Estimate per-library deflate payload size without creating an
            # APK/AAR or assuming Play Store's compression/delivery format.
            compressor = zlib.compressobj(6, zlib.DEFLATED, -15)
            with target.open("rb") as f:
                for block in iter(lambda: f.read(1024 * 1024), b""):
                    compressed += len(compressor.compress(block))
            compressed += len(compressor.flush())
        post, supplied = audit(tool, abi, list(dest.iterdir()), [dest], platform_dir)
        if set(post) != set(bundled):
            raise ValueError("stripped dependency closure changed")
    return raw, stripped, compressed

def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--readelf", required=True, type=Path)
    p.add_argument("--abi", choices=MACHINES, required=True)
    p.add_argument("--runtime-dir", action="append", type=Path, required=True)
    p.add_argument("--platform-dir", type=Path, required=True)
    p.add_argument("--strip-tool", type=Path, help="optional temporary debug-strip/deflate size estimate")
    p.add_argument("roots", nargs="+", type=Path)
    a = p.parse_args()
    try:
        bundled, supplied = audit(a.readelf, a.abi, a.roots, a.runtime_dir, a.platform_dir)
        sizes = estimate_release_size(a.readelf, a.strip_tool, a.abi, bundled, a.platform_dir) if a.strip_tool else None
    except (ValueError, OSError, subprocess.CalledProcessError) as e:
        p.exit(1, f"ELF audit failed: {e}\n")
    for name, path in bundled.items():
        print(f"{name}: {path.stat().st_size} bytes")
    print("NDK API stubs:", ", ".join(supplied))
    print(f"Closure: {len(bundled)} libraries, {sum(x.stat().st_size for x in bundled.values())} uncompressed bytes")
    if sizes:
        print(f"Size estimate: raw {sizes[0]}, debug-stripped {sizes[1]}, independent deflate payloads {sizes[2]} bytes")
    print("Static ELF dependency and LOAD alignment evidence only; not executed, packaged or published.")

if __name__ == "__main__":
    main()
