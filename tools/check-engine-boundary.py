"""Review-only lexical audit; Swift compilation remains the authoritative gate."""
from pathlib import Path
import json
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "Sources/PuzzleCore"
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
    files = {p.relative_to(root).as_posix(): p.read_text() for p in root.rglob("*.swift")}
    resources = {p.relative_to(root).as_posix() for p in root.rglob("*") if p.is_file() and p.suffix != ".swift"}
    errors = []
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
    print(f"Inventory verified: {len(manifest['mechanicsCandidates'])} candidate mechanics files, "
          f"{len(manifest['mixedContracts'])} mixed contracts, "
          f"{len(manifest['consumerOrAdapter'])} consumer/adapters, "
          f"{len(manifest['consumerResources'])} consumer resources.")
    print("No unreviewed lexical cross-boundary edges. Native and Linux compilation still required.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
