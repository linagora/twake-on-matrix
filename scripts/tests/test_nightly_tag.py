#!/usr/bin/env python3

import os
import subprocess
import tempfile
import unittest
from datetime import datetime, timezone
from pathlib import Path


SCRIPT_PATH = Path(__file__).resolve().parents[1] / "nightly-tag.sh"
STAMP = "202611270100"


class NightlyTagTest(unittest.TestCase):
    def setUp(self):
        temp_dir = tempfile.TemporaryDirectory()
        self.addCleanup(temp_dir.cleanup)
        self.remote = Path(temp_dir.name) / "remote.git"
        self.repo = Path(temp_dir.name) / "repo"
        self.env = os.environ.copy()
        self.env.pop("NIGHTLY_STAMP", None)
        self.env.update(
            {
                "GIT_CONFIG_GLOBAL": os.devnull,
                "GIT_CONFIG_NOSYSTEM": "1",
                "GIT_AUTHOR_NAME": "test",
                "GIT_AUTHOR_EMAIL": "test@example.invalid",
                "GIT_COMMITTER_NAME": "test",
                "GIT_COMMITTER_EMAIL": "test@example.invalid",
            }
        )
        for path in (self.remote, self.repo):
            path.mkdir()
        self.git("init", "--bare", "-q", cwd=self.remote)
        self.git("init", "-q", "-b", "main")
        self.git("remote", "add", "origin", str(self.remote))
        self.commit("initial")

    def git(self, *args, cwd=None):
        return subprocess.run(
            ["git", *args],
            cwd=cwd or self.repo,
            env=self.env,
            check=True,
            capture_output=True,
            text=True,
        ).stdout

    def commit(self, message):
        self.git("commit", "-q", "--allow-empty", "-m", message)

    def release(self, *tags):
        """Tag the current commit, then move main past it."""
        for tag in tags:
            self.git("tag", tag)
        self.commit(f"after {' '.join(tags)}")

    def run_script(self, stamp=STAMP, **env):
        self.assertTrue(SCRIPT_PATH.is_file(), f"missing script: {SCRIPT_PATH}")
        if stamp is not None:
            env["NIGHTLY_STAMP"] = stamp
        return subprocess.run(
            ["bash", str(SCRIPT_PATH)],
            cwd=self.repo,
            env={**self.env, **env},
            check=False,
            capture_output=True,
            text=True,
            timeout=10,
        )

    def assert_prints(self, expected_tag):
        result = self.run_script()

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(), [expected_tag])

    def test_next_patch_of_the_stable_release_carries_the_stamp(self):
        self.release("v2.29.0")

        self.assert_prints(f"v2.29.1-nightly.{STAMP}")

    def test_release_tag_without_v_prefix_counts(self):
        self.release("v2.27.0")
        self.release("2.28.0")

        self.assert_prints(f"v2.28.1-nightly.{STAMP}")

    def test_highest_release_wins_by_version_order(self):
        # Created highest first: neither tag age nor text order gives 2.10.0.
        self.release("v2.10.0")
        self.release("2.9.0")
        self.release("v2.9.9")

        self.assert_prints(f"v2.10.1-nightly.{STAMP}")

    def test_patch_is_incremented_as_a_number(self):
        self.release("v2.29.9")

        self.assert_prints(f"v2.29.10-nightly.{STAMP}")

    def test_release_not_reachable_from_head_counts(self):
        self.release("v2.28.0")
        self.git("checkout", "-q", "-b", "release")
        self.commit("release only")
        self.git("tag", "v2.29.0")
        self.git("checkout", "-q", "main")

        self.assert_prints(f"v2.29.1-nightly.{STAMP}")

    def test_nightly_and_unrelated_tags_are_ignored(self):
        self.release("v2.21.6")
        self.release(
            "v9.0.0-nightly.202601010100",
            "perf-baseline",
            "sdk-9.9.9",
            "v9.9.9.9",
            "v9",
        )

        self.assert_prints(f"v2.21.7-nightly.{STAMP}")

    def test_rc_above_the_stable_release_gives_its_version_as_is(self):
        self.release("v2.30.0")
        self.release("v3.0.0-rc01")
        self.release("v3.0.0-rc02")

        self.assert_prints(f"v3.0.0-nightly.{STAMP}")

    def test_rc_tag_without_v_prefix_counts(self):
        self.release("2.30.0")
        self.release("3.0.0-rc01")

        self.assert_prints(f"v3.0.0-nightly.{STAMP}")

    def test_rc_only_gives_its_version_as_is(self):
        self.release("v3.0.0-rc01")
        self.release("v3.0.0-rc02")

        self.assert_prints(f"v3.0.0-nightly.{STAMP}")

    def test_highest_rc_wins_by_version_order(self):
        self.release("v2.10.0-rc01")
        self.release("v2.9.0-rc01")

        self.assert_prints(f"v2.10.0-nightly.{STAMP}")

    def test_released_rc_gives_the_next_patch_of_its_stable_tag(self):
        self.release("v3.0.0-rc02")
        self.release("v3.0.0")

        self.assert_prints(f"v3.0.1-nightly.{STAMP}")

    def test_rc_of_a_version_already_released_is_ignored(self):
        self.release("v2.21.7-rc01")
        self.release("v2.21.7")

        self.assert_prints(f"v2.21.8-nightly.{STAMP}")

    def test_old_rc_below_the_latest_stable_does_not_win(self):
        self.release("v2.21.7-rc01")
        self.release("v2.30.0")

        self.assert_prints(f"v2.30.1-nightly.{STAMP}")

    def test_commits_after_the_last_nightly_are_shipped(self):
        self.release("v2.29.0")
        self.release("v2.29.1-nightly.202611260100")

        self.assert_prints(f"v2.29.1-nightly.{STAMP}")

    def test_nothing_is_printed_when_head_already_has_a_nightly(self):
        self.release("v2.29.0")
        self.git("tag", "v2.29.1-nightly.202611260100")

        result = self.run_script()

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), "")

    def test_annotated_nightly_on_head_among_other_tags_counts(self):
        self.release("v2.29.0")
        self.git("tag", "perf-baseline")
        self.git("tag", "-a", "v2.29.1-nightly.202611260100", "-m", "nightly")

        result = self.run_script()

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), "")

    def test_stamp_defaults_to_the_current_utc_minute(self):
        self.release("v2.29.0")

        def utc_minute():
            return datetime.now(timezone.utc).strftime("%Y%m%d%H%M")

        before = utc_minute()
        # UTC+14: a local-time stamp cannot pass.
        result = self.run_script(stamp=None, TZ="Pacific/Kiritimati")
        after = utc_minute()

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertRegex(result.stdout.strip(), r"^v2\.29\.1-nightly\.\d{12}$")
        stamp = result.stdout.strip().rsplit(".", 1)[1]
        self.assertTrue(before <= stamp <= after, f"{before} <= {stamp} <= {after}")

    def test_no_stable_and_no_rc_is_an_error(self):
        self.release("v2.29.1-nightly.202611260100", "perf", "v9", "sdk-9.9.9")

        result = self.run_script()

        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(result.stdout.strip(), "")
        self.assertNotEqual(result.stderr.strip(), "")

    def test_no_tag_is_created_or_pushed(self):
        self.release("v2.29.0")
        before = self.git("show-ref", "--tags")

        result = self.run_script()

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.git("show-ref", "--tags"), before)
        self.assertEqual(self.git("for-each-ref", cwd=self.remote), "")


if __name__ == "__main__":
    unittest.main()
