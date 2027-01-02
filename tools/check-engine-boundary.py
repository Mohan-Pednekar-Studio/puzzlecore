"""Review-only lexical audit; Swift compilation remains the authoritative gate."""
from pathlib import Path
import json
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "Sources"
MANIFEST = ROOT / "docs/engine-boundary.json"

DECLARATION = re.compile(
    r"^(?:(?:public|internal|private|fileprivate|package|final|indirect)\s+)*"
    r"(?:enum|struct|class|actor|protocol|typealias)\s+(\w+)", re.M
)
TOKENS = re.compile(r"\b[A-Za-z_]\w*\b")


def source_tokens(source):
    # Deliberately conservative: remove line comments only. References inside
    # strings/block comments can be flagged for review. This is NOT a Swift parser.
    return set(TOKENS.findall(re.sub(r"//[^\n]*", "", source)))


def inspect(root, manifest):
    groups = [manifest[k] for k in ("mechanicsCandidates", "mixedContracts", "consumerOrAdapter")]
    classified = [name for group in groups for name in group]
    candidates = set(groups[0])
    split = (root / "PuzzleMechanics").is_dir() and (root / "PuzzleCore").is_dir()
    grouped = [root / "PuzzleMechanics", root / "PuzzleCore"] if split else [root]
    files = {}
    resources = set()
    errors = []
    for directory in grouped:
        for p in directory.rglob("*"):
            if not p.is_file():
                continue
            name = p.relative_to(directory).as_posix()
            if p.suffix == ".swift":
                if name in files:
                    errors.append(f"Duplicate source across targets: {name}")
                files[name] = p.read_text()
                if split and (name in candidates) != (directory.name == "PuzzleMechanics"):
                    errors.append(f"Incorrect physical target membership: {name}")
            else:
                resources.add(name)
                if split and directory.name == "PuzzleMechanics":
                    errors.append(f"Mechanics target cannot contain consumer resources: {name}")
    # Native ABI adapters are a separate optional, product-neutral target.
    # They do not belong to the mechanics rules or consumer inventories.
    adapter_dir = root / "PuzzleMechanicsC"
    adapter_files = {}
    if adapter_dir.is_dir():
        for p in adapter_dir.rglob("*"):
            if not p.is_file():
                continue
            name = p.relative_to(adapter_dir).as_posix()
            if p.suffix != ".swift":
                errors.append(f"Native adapter cannot contain resources: {name}")
                continue
            adapter_files[name] = p.read_text()
    if set(manifest.get("nativeAdapterSources", [])) != set(adapter_files):
        errors.append("Native adapter inventory mismatch")
    for name, source in adapter_files.items():
        clean = re.sub(r"//[^\n]*", "", source)
        imports = re.findall(r"^\s*(?:@\w+\s+)*import\s+(?:(?:struct|class|enum|protocol|typealias|let|var|func)\s+)?(\w+)", clean, re.M)
        for module in imports:
            if module not in {"Foundation", "PuzzleMechanics"}:
                errors.append(f"Native adapter product/platform import: {name} -> {module}")
    presentation_dir = root / "PuzzleBoardPresentation"
    presentation_files = {}
    if presentation_dir.is_dir():
        for p in presentation_dir.rglob("*"):
            if not p.is_file():
                continue
            name = p.relative_to(presentation_dir).as_posix()
            if p.suffix != ".swift":
                errors.append(f"Presentation adapter cannot contain resources: {name}")
                continue
            presentation_files[name] = p.read_text()
    if set(manifest.get("presentationAdapterSources", [])) != set(presentation_files):
        errors.append("Presentation adapter inventory mismatch")
    for name, source in presentation_files.items():
        clean = re.sub(r"//[^\n]*", "", source)
        imports = re.findall(r"^\s*(?:@\w+\s+)*import\s+(?:(?:struct|class|enum|protocol|typealias|let|var|func)\s+)?(\w+)", clean, re.M)
        for module in imports:
            if module not in {"Foundation", "PuzzleMechanics", "SwiftUI", "CoreGraphics"}:
                errors.append(f"Presentation adapter product import: {name} -> {module}")
    if len(set(classified)) != len(classified):
        errors.append("Duplicate Swift inventory entries")
    if set(classified) != set(files):
        errors.append(f"Swift inventory mismatch: unclassified {sorted(set(files)-set(classified))}; missing {sorted(set(classified)-set(files))}")
    if set(manifest["consumerResources"]) != resources:
        errors.append("Consumer resource inventory mismatch")
    allowed = set(manifest["approvedCandidateEdges"])
    if not allowed <= set(groups[1]):
        errors.append("Temporary cross-boundary edges must identify reviewed mixed contracts")
    # Find top-level declared type names. Use a multimap rather than masking a
    # duplicate name. All hits are source review prompts, not compile results.
    declarations = {}
    for filename, source in files.items():
        for symbol in DECLARATION.findall(source):
            declarations.setdefault(symbol, set()).add(filename)
    edges = set()
    for name, source in adapter_files.items():
        for token in source_tokens(source):
            for target in declarations.get(token, ()):
                if target not in candidates:
                    errors.append(f"Native adapter consumer coupling: {name} -> {target} ({token})")
    for name, source in presentation_files.items():
        for token in source_tokens(source):
            for target in declarations.get(token, ()):
                if target not in candidates:
                    errors.append(f"Presentation adapter consumer coupling: {name} -> {target} ({token})")
    for filename in sorted(candidates & set(files)):
        for token in source_tokens(files[filename]):
            for target in declarations.get(token, ()):
                if target not in candidates:
                    edges.add((filename, target))
                    if target not in allowed:
                        errors.append(f"New candidate coupling: {filename} -> {target} ({token})")
    return errors, edges


def main():
    manifest = json.loads(MANIFEST.read_text())
    errors, edges = inspect(SOURCE, manifest)
    for source, target in sorted(edges):
        print(f"Reviewed temporary dependency: {source} -> {target}")
    for error in sorted(set(errors)):
        print(error, file=sys.stderr)
    if errors:
        return 1
    print(f"Inventory verified: {len(manifest['mechanicsCandidates'])} mechanics target files, "
          f"{len(manifest['mixedContracts'])} mixed contracts, "
          f"{len(manifest['consumerOrAdapter'])} consumer/adapters, "
          f"{len(manifest['consumerResources'])} consumer resources, "
          f"{len(manifest.get('nativeAdapterSources', []))} native adapter sources, "
          f"{len(manifest.get('presentationAdapterSources', []))} presentation adapter sources.")
    print("No unreviewed lexical cross-boundary edges. Actual target compilation still required.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
