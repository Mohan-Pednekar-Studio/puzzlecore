"""Real Linux ELF fixtures, not Android execution."""
from pathlib import Path
import subprocess
import tempfile
import unittest
from check_android_elf import audit, estimate_release_size

def build(out, source, alignment=16384, *extra):
    result=subprocess.run(["gcc", "-shared", "-fPIC", "-nostdlib",
                           f"-Wl,-z,max-page-size={alignment}", f"-Wl,-soname,{out.name}",
                           *extra, "-x", "c", "-", "-o", str(out)],
                          input=source, text=True, capture_output=True)
    if result.returncode:
        raise RuntimeError(result.stderr)

class AuditTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory()
        self.root=Path(self.tmp.name)
        self.runtime=self.root/"runtime"; self.runtime.mkdir()
        self.platform=self.root/"platform"; self.platform.mkdir()
        self.apps=self.root/"apps"; self.apps.mkdir()
        self.lib=self.runtime/"libdep.so"
        self.app=self.apps/"libroot.so"
        build(self.lib, "int dep(void){return 4;}")
        build(self.app, "extern int dep(void); int app(void){return dep();}",
              16384, "-Wl,--no-as-needed", f"-L{self.runtime}", "-ldep")
    def tearDown(self):
        self.tmp.cleanup()
    def check(self, abi="x86_64", extra=()):
        return audit(Path("/usr/bin/readelf"), abi, [self.app], [self.runtime, *extra], self.platform)
    def test_actual_recursive_closure(self):
        bundled, supplied=self.check()
        self.assertEqual(set(bundled), {"libroot.so","libdep.so"})
        self.assertEqual(supplied, [])
    def test_debug_strip_only_temporary_copies(self):
        build(self.lib,"int dep(void){return 4;}",16384,"-g")
        before = self.lib.read_bytes()
        bundled, supplied = self.check()
        raw, stripped, compressed = estimate_release_size(
            Path("/usr/bin/readelf"), Path("/usr/bin/strip"), "x86_64", bundled, self.platform)
        self.assertLess(stripped, raw)
        self.assertLess(compressed, stripped)
        self.assertEqual(self.lib.read_bytes(), before)
    def test_missing_dependency(self):
        self.lib.unlink()
        with self.assertRaisesRegex(ValueError, "unresolved"):
            self.check()
    def test_platform_stub(self):
        self.lib.rename(self.platform/self.lib.name)
        self.assertEqual(self.check()[1], ["libdep.so"])
    def test_cpp_runtime_not_treated_as_platform(self):
        cpp=self.runtime/"libc++_shared.so"
        build(cpp,"int cpp(void){return 4;}")
        build(self.app,"extern int cpp(void); int app(void){return cpp();}",
              16384,"-Wl,--no-as-needed",f"-L{self.runtime}","-l:libc++_shared.so")
        cpp.rename(self.platform/cpp.name)
        with self.assertRaisesRegex(ValueError,"unresolved"):
            self.check()
    def test_wrong_architecture(self):
        with self.assertRaisesRegex(ValueError, "wrong architecture"):
            self.check("arm64-v8a")
    def test_unaligned_transitive_dependency(self):
        build(self.lib, "int dep(void){return 4;}", 4096)
        with self.assertRaisesRegex(ValueError, "LOAD not 16 KiB"):
            self.check()
    def test_duplicate_dependency(self):
        other=self.root/"other"; other.mkdir()
        build(other/self.lib.name,"int dep(void){return 7;}")
        with self.assertRaisesRegex(ValueError, "ambiguous"):
            self.check(extra=(other,))
    def test_runtime_origin_search_path(self):
        build(self.lib,"int dep(void){return 4;}",16384,"-Wl,-rpath,$ORIGIN")
        self.assertIn(self.lib.name,self.check()[0])
    def test_runtime_escape_search_path(self):
        build(self.lib,"int dep(void){return 4;}",16384,"-Wl,-rpath,$ORIGIN/../other")
        with self.assertRaisesRegex(ValueError,"runtime search path"):
            self.check()
    def test_runtime_absolute_search_path(self):
        build(self.lib,"int dep(void){return 4;}",16384,"-Wl,-rpath,/tmp")
        with self.assertRaisesRegex(ValueError, "runtime search path"):
            self.check()
    def test_symlink_escape(self):
        target=self.root/self.lib.name
        self.lib.rename(target)
        self.lib.symlink_to(target)
        with self.assertRaisesRegex(ValueError, "symlink escapes"):
            self.check()

if __name__ == "__main__":
    unittest.main()
