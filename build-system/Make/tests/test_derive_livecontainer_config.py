"""Regression tests for the opt-in LiveContainer build configuration."""

import json
from pathlib import Path
import sys
import tempfile
import unittest

MAKE = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(MAKE))
from BuildConfiguration import build_configuration_from_json
from DeriveLiveContainerConfig import derive


class LiveContainerConfigTests(unittest.TestCase):
    def test_only_icloud_and_siri_settings_change_in_generated_build(self):
        normal = MAKE.parent / "appstore-configuration.json"
        original = normal.read_bytes()
        with tempfile.TemporaryDirectory() as tmp:
            variant = Path(tmp) / "livecontainer.json"
            derive(normal, variant)
            self.assertIs(json.loads(original)["enable_icloud"], True)
            self.assertIs(json.loads(original)["enable_siri"], True)
            expected = dict(json.loads(original), enable_icloud=False, enable_siri=False)
            self.assertEqual(json.loads(variant.read_text()), expected)
            self.assertIs(json.loads(variant.read_text())["enable_icloud"], False)
            self.assertEqual(normal.read_bytes(), original)

            def variables(config):
                target = Path(tmp) / "variables.bzl"
                build_configuration_from_json(config).write_to_variables_file(
                    "bazel", False, "production", target
                )
                return target.read_text()

            base_vars = variables(normal)
            self.assertIn("telegram_enable_icloud = True\n", base_vars)
            self.assertEqual(variables(variant), base_vars.replace(
                "telegram_enable_icloud = True\n", "telegram_enable_icloud = False\n"
            ).replace("telegram_enable_siri = True\n", "telegram_enable_siri = False\n"))

    def test_never_overwrites_input_or_existing_output(self):
        with tempfile.TemporaryDirectory() as tmp:
            source = Path(tmp) / "source.json"
            original = '{"enable_icloud":true,"enable_siri":true}'
            source.write_text(original)
            with self.assertRaises(FileExistsError):
                derive(source, source)
            self.assertEqual(source.read_text(), original)
            other = Path(tmp) / "existing.json"
            other.write_text("keep me")
            with self.assertRaises(FileExistsError):
                derive(source, other)
            self.assertEqual(other.read_text(), "keep me")

    def test_unexpected_source_creates_no_output(self):
        with tempfile.TemporaryDirectory() as tmp:
            source, dest = Path(tmp) / "source.json", Path(tmp) / "new.json"
            for content in ('{}', '{"enable_icloud":"true"}', '{"enable_icloud":1}',
                            '{"enable_icloud":false}', '{"enable_icloud":true}',
                            '{"enable_icloud":true,"enable_siri":"true"}',
                            '{"enable_icloud":true,"enable_siri":false}', '[true]', 'not JSON'):
                with self.subTest(content=content):
                    source.write_text(content)
                    with self.assertRaises(ValueError):
                        derive(source, dest)
                    self.assertFalse(dest.exists())


if __name__ == "__main__":
    unittest.main()
