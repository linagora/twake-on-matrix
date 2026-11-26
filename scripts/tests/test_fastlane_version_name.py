#!/usr/bin/env python3

import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


REPO_ROOT = Path(__file__).resolve().parents[2]

# Runs a real lane in plain Ruby. Every fastlane action is a no-op, so there is
# no network and no credential; only what the lane reads and writes is faked.
LANE_RUNNER = r"""
class Lanes
  def initialize(tag) = (@tag, @lanes = tag, {})
  def platform(_name) = yield
  def lane(name, &block) = @lanes[name] = block
  def run(name) = instance_exec({}, &@lanes.fetch(name.to_sym))
  def last_git_tag(*) = @tag
  def latest_testflight_build_number(*, **) = 41
  def google_play_track_version_codes(*, **) = [41]
  def increment_version_number(version_number:, **) = puts(version_number)
  def method_missing(*, **) = nil
  def respond_to_missing?(*) = true
end

# The Fastfile sees these locals: none may be named like a DSL word (`lane`).
fastfile, lane_name, tag = ARGV
lanes = Lanes.new(tag)
lanes.instance_eval(File.read(fastfile), fastfile)
lanes.run(lane_name)
"""

VERSION_NAME_BY_TAG = {
    "v2.29.1-nightly.202611270100": "2.29.1",
    "v2.29.0": "2.29.0",
    "2.28.0": "2.28.0",
    "v2.21.7-rc01": "2.21.7",
}


@unittest.skipIf(shutil.which("ruby") is None, "ruby is not installed")
class FastlaneVersionNameTest(unittest.TestCase):
    def run_lane(self, platform, lane, tag, cwd):
        result = subprocess.run(
            [
                "ruby",
                "-e",
                LANE_RUNNER,
                str(REPO_ROOT / platform / "fastlane" / "Fastfile"),
                lane,
                tag,
            ],
            cwd=cwd,
            check=False,
            capture_output=True,
            text=True,
            timeout=30,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        return result.stdout

    def test_testflight_version_name_is_the_numeric_part_of_the_tag(self):
        for tag, version_name in VERSION_NAME_BY_TAG.items():
            with self.subTest(tag=tag), tempfile.TemporaryDirectory() as temp_dir:
                output = self.run_lane("ios", "beta", tag, temp_dir)

                self.assertEqual(output.splitlines(), [version_name])

    def test_play_store_version_name_is_the_numeric_part_of_the_tag(self):
        for tag, version_name in VERSION_NAME_BY_TAG.items():
            with self.subTest(tag=tag), tempfile.TemporaryDirectory() as temp_dir:
                # The lane edits ../../pubspec.yaml from android/fastlane.
                lane_dir = Path(temp_dir) / "android" / "fastlane"
                lane_dir.mkdir(parents=True)
                pubspec = Path(temp_dir) / "pubspec.yaml"
                pubspec.write_text("name: fluffychat\nversion: 1.0.0+1\n")

                self.run_lane("android", "set_build_code_internal", tag, lane_dir)

                self.assertRegex(
                    pubspec.read_text(),
                    rf"(?m)^version: {version_name.replace('.', r'[.]')}\+\d+$",
                )


if __name__ == "__main__":
    unittest.main()
