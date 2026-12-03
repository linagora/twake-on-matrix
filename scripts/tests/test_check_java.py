#!/usr/bin/env python3

import os
import subprocess
import tempfile
import unittest
from pathlib import Path


SCRIPT_PATH = Path(__file__).resolve().parents[1] / "ci" / "check-java.sh"


def fake_java(java_home, *lines):
    java = Path(java_home) / "bin" / "java"
    java.parent.mkdir(parents=True, exist_ok=True)
    # Java prints its version on stderr.
    echoes = "".join(f"echo '{line}' >&2\n" for line in lines)
    java.write_text(f"#!/bin/sh\n{echoes}")
    java.chmod(0o755)


class CheckJavaTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)

    def run_script(self, java_home, major="17", path_java=None):
        env = {"PATH": "/usr/bin:/bin"}
        if path_java:
            fake_java(self.root / "pathjdk", path_java)
            env["PATH"] = f"{self.root / 'pathjdk' / 'bin'}:{env['PATH']}"
        if java_home is not None:
            env["JAVA_HOME"] = str(java_home)
        return subprocess.run(
            ["bash", str(SCRIPT_PATH), major],
            env=env, capture_output=True, text=True,
        )

    def assert_fails(self, result, *needles):
        out = result.stdout + result.stderr
        self.assertNotEqual(result.returncode, 0, out)
        self.assertIn("::error::", out)
        for needle in needles:
            self.assertIn(needle, out)

    def test_java_home_unset_or_empty_fails_even_with_java_on_path(self):
        for name, home in (("unset", None), ("empty", "")):
            with self.subTest(name):
                result = self.run_script(home, path_java='openjdk version "17.0.21"')
                self.assert_fails(result, "JAVA_HOME")

    def test_missing_java_binary_fails(self):
        home = self.root / "empty-jdk"
        home.mkdir()
        self.assert_fails(self.run_script(home))

    def test_wrong_major_fails_and_names_expected_major(self):
        for version in ("25.0.5", "1.7.0", "170.0.1", "25.0.17", "1.8.0_392"):
            with self.subTest(version):
                home = self.root / f"jdk-{version}"
                fake_java(home, f'openjdk version "{version}" 2026-01-01')
                self.assert_fails(self.run_script(home), "17")

    def test_expected_major_passes(self):
        for version_line in (
            'openjdk version "17.0.21" 2026-01-01',
            'openjdk version "17"',
        ):
            with self.subTest(version_line):
                home = self.root / f"jdk-ok-{abs(hash(version_line))}"
                fake_java(home, version_line)
                result = self.run_script(home)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_picked_up_line_does_not_hide_the_version_line(self):
        home = self.root / "jdk-picked-up-ok"
        fake_java(
            home,
            "Picked up JAVA_TOOL_OPTIONS: -Xmx2g",
            'openjdk version "17.0.21" 2025-10-21',
        )
        result = self.run_script(home)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(result.stdout.strip(), 'openjdk version "17.0.21" 2025-10-21')

    def test_picked_up_line_wrong_major_names_the_found_version(self):
        home = self.root / "jdk-picked-up-bad"
        fake_java(home, "Picked up JAVA_TOOL_OPTIONS: -Xmx2g", 'openjdk version "25.0.1"')
        self.assert_fails(self.run_script(home), "25.0.1")


if __name__ == "__main__":
    unittest.main()
