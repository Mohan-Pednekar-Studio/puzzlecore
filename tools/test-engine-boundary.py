import importlib.util
from pathlib import Path
import tempfile
import unittest

spec = importlib.util.spec_from_file_location("boundary", Path(__file__).with_name("check-engine-boundary.py"))
boundary = importlib.util.module_from_spec(spec)
spec.loader.exec_module(boundary)


class BoundaryTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.manifest = {
            "mechanicsCandidates": ["Rules.swift"],
            "mixedContracts": ["Model.swift"],
            "consumerOrAdapter": ["Product.swift"],
            "consumerResources": [],
            "approvedCandidateEdges": {"Model.swift": "temporary"},
        }
        self.write("Rules.swift", "enum Rules { static func rules(_ p: Model) {} }")
        self.write("Model.swift", "struct Model {}")
        self.write("Product.swift", "struct Product {}")

    def write(self, name, source):
        (self.root / name).write_text(source)

    def check(self):
        return boundary.inspect(self.root, self.manifest)

    def test_reviewed_temporary_edge(self):
        self.assertEqual(self.check(), ([], {("Rules.swift", "Model.swift")}))

    def test_unreviewed_product_edge_rejected(self):
        self.write("Rules.swift", "enum Rules { static func f(_ p: Product) {} }")
        self.assertIn("New candidate coupling: Rules.swift -> Product.swift (Product)", self.check()[0])

    def test_unclassified_swift_source_rejected(self):
        self.write("Unexpected.swift", "struct Surprise {}")
        self.assertTrue(any("unclassified" in e for e in self.check()[0]))

    def test_unclassified_resource_rejected(self):
        self.write("store.json", "{}")
        self.assertIn("Consumer resource inventory mismatch", self.check()[0])

    def test_physical_neutral_target_has_no_consumer_resources_or_duplicate_sources(self):
        mech = self.root / "PuzzleMechanics"
        consumer = self.root / "PuzzleCore"
        mech.mkdir(); consumer.mkdir()
        (mech / "Rules.swift").write_text("enum Rules {}")
        (consumer / "Model.swift").write_text("struct Model {}")
        (consumer / "Product.swift").write_text("struct Product {}")
        self.assertEqual(self.check(), ([], set()))
        (mech / "store.json").write_text("{}")
        self.assertTrue(any("Mechanics target cannot contain consumer resources" in e for e in self.check()[0]))
        (mech / "store.json").unlink()
        (consumer / "Rules.swift").write_text("enum Rules {}")
        self.assertTrue(any("Duplicate source across targets" in e for e in self.check()[0]))

    def test_native_adapter_cannot_import_or_reference_consumer(self):
        adapter = self.root / "PuzzleMechanicsC"
        adapter.mkdir()
        (adapter / "WireABI.swift").write_text("import Foundation\nimport PuzzleMechanics\nfunc bridge() {}")
        self.manifest["nativeAdapterSources"] = ["WireABI.swift"]
        # Materialize the existing split so the adapter is a distinct target.
        mech = self.root / "PuzzleMechanics"
        consumer = self.root / "PuzzleCore"
        mech.mkdir(); consumer.mkdir()
        (mech / "Rules.swift").write_text("enum Rules {}")
        (consumer / "Model.swift").write_text("struct Model {}")
        (consumer / "Product.swift").write_text("struct Product {}")
        self.assertEqual(self.check(), ([], set()))
        (adapter / "WireABI.swift").write_text("import PuzzleCore\nfunc bridge(_ p: Product) {}")
        self.assertTrue(any("Native adapter product/platform import" in e for e in self.check()[0]))
        self.assertTrue(any("Native adapter consumer coupling" in e for e in self.check()[0]))
        (adapter / "other.swift").write_text("func surprise() {}")
        self.assertIn("Native adapter inventory mismatch", self.check()[0])

    def test_presentation_adapter_is_separate_and_neutral(self):
        adapter = self.root / "PuzzleBoardPresentation"
        adapter.mkdir()
        mech = self.root / "PuzzleMechanics"
        consumer = self.root / "PuzzleCore"
        mech.mkdir(); consumer.mkdir()
        (mech / "Rules.swift").write_text("enum Rules {}")
        (consumer / "Model.swift").write_text("struct Model {}")
        (consumer / "Product.swift").write_text("struct Product {}")
        board = adapter / "Board.swift"
        board.write_text("import Foundation\nimport PuzzleMechanics\nimport SwiftUI\nstruct Board {}")
        self.manifest["presentationAdapterSources"] = ["Board.swift"]
        self.assertEqual(self.check(), ([], set()))
        board.write_text("import PuzzleCore\nstruct Board { let p: Product }")
        self.assertTrue(any("Presentation adapter product import" in e for e in self.check()[0]))
        self.assertTrue(any("Presentation adapter consumer coupling" in e for e in self.check()[0]))
        (adapter / "image.png").write_bytes(b"asset")
        (adapter / "Unexpected.swift").write_text("struct Surprise {}")
        self.assertTrue(any("Presentation adapter cannot contain resources" in e for e in self.check()[0]))
        self.assertIn("Presentation adapter inventory mismatch", self.check()[0])

    def test_known_allowance_cannot_include_product(self):
        self.manifest["approvedCandidateEdges"]["Product.swift"] = "not valid"
        self.assertTrue(any("mixed contracts" in e for e in self.check()[0]))


if __name__ == "__main__":
    unittest.main()
