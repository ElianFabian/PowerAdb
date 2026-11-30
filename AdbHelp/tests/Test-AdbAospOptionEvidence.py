import importlib.util
from pathlib import Path
import tempfile
import unittest


path = Path(__file__).resolve().parents[1] / "scripts" / "Find-AdbAospOptionEvidence.py"
spec = importlib.util.spec_from_file_location("option_evidence", path)
scanner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(scanner)


class OptionEvidenceTests(unittest.TestCase):
    def test_nested_options_are_excluded(self):
        diff = "@@ -1 +1,3 @@\n   --existing: description\n+  --usage: aggregate stats\n+     --proto: nested option"
        self.assertEqual(scanner.added_options(diff), ["--usage"])

    def test_only_argument_branches_in_the_configured_parser_count(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "Parser.java").write_text(
                'if ("--outside".equals(arg)) {}\n'
                'if ("--proto".equals(arg)) {}\n'
                'if (!arg.equals("--negative")) {}\n'
                'writer.println("--help: show usage");\n',
                encoding="utf-8",
            )
            scope = dict(file="Parser.java", url="https://example.com/Parser.java",
                         argumentPattern="arg", lines=[2, 4])
            self.assertEqual(scanner.parser_match(scope, root, "--proto")["line"], 2)
            for option in ("--pro", "--outside", "--negative", "--help"):
                self.assertIsNone(scanner.parser_match(scope, root, option))
            scope["file"] = "Unavailable.java"
            self.assertIsNone(scanner.parser_match(scope, root, "--proto"))


if __name__ == "__main__":
    unittest.main()
