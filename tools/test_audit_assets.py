import tempfile
import unittest
from pathlib import Path
from audit_assets import audit, valid_id

class AuditTests(unittest.TestCase):
    def test_aliases_and_invalid(self):
        with tempfile.TemporaryDirectory() as folder:
            stage = Path(folder)
            (stage / "a.png").write_bytes(b"x")
            mapping = {"original.pvr": "a.png", "original.png": "a.png", "lost": "missing.wav", "invalid": "a.png"}
            result = audit(mapping, {"a.png": "rbxassetid://123", "invalid": False}, stage)
            self.assertEqual(result["mapped"], 2)
            self.assertEqual(result["unique_files"], 2)
            self.assertEqual(result["missing_ids"], ["lost"])
            self.assertEqual(result["invalid_ids"], ["invalid"])
            self.assertEqual(result["missing_files"], ["lost"])
        self.assertFalse(valid_id(0))
        self.assertFalse(valid_id(True))
        self.assertFalse(valid_id("１２３"))

if __name__ == "__main__":
    unittest.main()
