#!/usr/bin/env python3

import os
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

IOS_BETA = ("ios", "beta")
ANDROID_BUILD_CODE = ("android", "set_build_code_internal")

# Two tags can sit on one commit: the workflow ref decides, not last_git_tag.
REF_WINS_CASES = [
    ("v2.31.0", "v2.30.1-nightly.202612040100", "2.31.0"),
    ("v2.30.1-nightly.202612040100", "v2.31.0", "2.30.1"),
]


@unittest.skipIf(shutil.which("ruby") is None, "ruby is not installed")
class FastlaneVersionNameTest(unittest.TestCase):
    # lane is (platform, lane name); ref is (GITHUB_REF_TYPE, GITHUB_REF_NAME).
    def run_lane(self, lane, tag, cwd, ref=None):
        platform, lane_name = lane
        # The CI machine sets GITHUB_*: the lane only sees what the case gives.
        env = {k: v for k, v in os.environ.items() if not k.startswith("GITHUB_")}
        if ref:
            env.update(GITHUB_REF_TYPE=ref[0], GITHUB_REF_NAME=ref[1])
        result = subprocess.run(
            [
                "ruby",
                "-e",
                LANE_RUNNER,
                str(REPO_ROOT / platform / "fastlane" / "Fastfile"),
                lane_name,
                tag,
            ],
            cwd=cwd,
            env=env,
            check=False,
            capture_output=True,
            text=True,
            timeout=30,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        return result.stdout

    def assert_testflight_version(self, tag, version_name, ref=None):
        with tempfile.TemporaryDirectory() as temp_dir:
            output = self.run_lane(IOS_BETA, tag, temp_dir, ref)

            self.assertEqual(output.splitlines(), [version_name])

    def assert_play_store_version(self, tag, version_name, ref=None):
        with tempfile.TemporaryDirectory() as temp_dir:
            # The lane edits ../../pubspec.yaml from android/fastlane.
            lane_dir = Path(temp_dir) / "android" / "fastlane"
            lane_dir.mkdir(parents=True)
            pubspec = Path(temp_dir) / "pubspec.yaml"
            pubspec.write_text("name: fluffychat\nversion: 1.0.0+1\n")

            self.run_lane(ANDROID_BUILD_CODE, tag, lane_dir, ref)

            self.assertRegex(
                pubspec.read_text(),
                rf"(?m)^version: {version_name.replace('.', r'[.]')}\+\d+$",
            )

    def test_testflight_version_name_is_the_numeric_part_of_the_tag(self):
        for tag, version_name in VERSION_NAME_BY_TAG.items():
            with self.subTest(tag=tag):
                self.assert_testflight_version(tag, version_name)

    def test_play_store_version_name_is_the_numeric_part_of_the_tag(self):
        for tag, version_name in VERSION_NAME_BY_TAG.items():
            with self.subTest(tag=tag):
                self.assert_play_store_version(tag, version_name)

    def test_testflight_version_name_follows_the_workflow_ref_on_a_tag(self):
        for ref, last_tag, version_name in REF_WINS_CASES:
            with self.subTest(ref=ref):
                self.assert_testflight_version(last_tag, version_name, ("tag", ref))

    def test_play_store_version_name_follows_the_workflow_ref_on_a_tag(self):
        for ref, last_tag, version_name in REF_WINS_CASES:
            with self.subTest(ref=ref):
                self.assert_play_store_version(last_tag, version_name, ("tag", ref))

    def test_version_name_follows_last_git_tag_on_a_branch(self):
        self.assert_testflight_version("v2.30.1", "2.30.1", ("branch", "main"))


if __name__ == "__main__":
    unittest.main()
