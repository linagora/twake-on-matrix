#!/usr/bin/env python3

import os
import subprocess
import tempfile
import unittest
from pathlib import Path


SCRIPT_PATH = Path(__file__).resolve().parents[1] / "ci" / "check-semver-bump.sh"


class CheckSemverBumpTest(unittest.TestCase):
    def setUp(self):
        temp_dir = tempfile.TemporaryDirectory()
        self.addCleanup(temp_dir.cleanup)
        self.repo = Path(temp_dir.name) / "repo"
        self.repo.mkdir()
        self.env = os.environ.copy()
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
        self.git("init", "-q", "-b", "main")
        self.commit("chore: initial")

    def git(self, *args):
        return subprocess.run(
            ["git", *args],
            cwd=self.repo,
            env=self.env,
            check=True,
            capture_output=True,
            text=True,
        ).stdout.strip()

    def commit(self, message):
        self.git("commit", "-q", "--allow-empty", "-m", message)

    def release(self, *tags):
        """Tag the current commit."""
        for tag in tags:
            self.git("tag", tag)

    def run_script(self, *args):
        self.assertTrue(SCRIPT_PATH.is_file(), f"missing script: {SCRIPT_PATH}")
        return subprocess.run(
            ["bash", str(SCRIPT_PATH), *args],
            cwd=self.repo,
            env=self.env,
            check=False,
            capture_output=True,
            text=True,
            timeout=20,
        )

    @staticmethod
    def output(result):
        return result.stdout + result.stderr

    def assert_passes(self, *args):
        result = self.run_script(*args)
        self.assertEqual(result.returncode, 0, self.output(result))
        return result

    def assert_fails(self, *args, required=None, actual=None, subjects=()):
        result = self.run_script(*args)
        out = self.output(result)
        self.assertNotEqual(result.returncode, 0, out)
        errors = [line for line in out.splitlines() if "::error::" in line]
        self.assertTrue(errors, f"no ::error:: line in: {out}")
        if required:
            self.assertTrue(any(required in line for line in errors), out)
        if actual:
            self.assertTrue(any(actual in line for line in errors), out)
        for subject in subjects:
            self.assertIn(subject, out)
        return result

    def start_from(self, tag="v2.27.0"):
        self.release(tag)

    # --- required bump and actual bump ---

    def test_patch_with_a_feat_fails_and_lists_the_feat(self):
        self.start_from("v2.27.0")
        self.commit("feat: add video call button")
        self.commit("fix: crash on startup")

        self.assert_fails(
            "2.27.1",
            required="minor",
            actual="patch",
            subjects=["feat: add video call button"],
        )

    def test_failure_does_not_list_commits_that_do_not_require_the_bump(self):
        self.start_from("v2.27.0")
        self.commit("feat: add video call button")
        self.commit("fix: crash on startup")

        result = self.assert_fails("2.27.1")

        self.assertNotIn("fix: crash on startup", self.output(result))

    def test_patch_with_only_fixes_passes(self):
        self.start_from("v2.27.0")
        self.commit("fix: crash on startup")
        self.commit("chore: bump deps")

        self.assert_passes("2.27.1")

    def test_minor_with_a_feat_passes(self):
        self.start_from("v2.27.0")
        self.commit("feat(chat): add reactions")

        self.assert_passes("2.28.0")

    def test_scoped_feat_requires_minor(self):
        self.start_from("v2.27.0")
        self.commit("feat(chat): add reactions")

        self.assert_fails("2.27.1", required="minor", actual="patch")

    def test_minor_with_only_fixes_is_allowed(self):
        self.start_from("v2.27.0")
        self.commit("fix: crash on startup")

        self.assert_passes("2.28.0")

    def test_major_with_no_breaking_change_is_allowed(self):
        self.start_from("v2.27.0")
        self.commit("feat: add reactions")

        self.assert_passes("3.0.0")

    def test_bang_after_type_requires_major(self):
        self.start_from("v2.27.0")
        self.commit("fix!: drop old session format")

        self.assert_fails(
            "2.28.0",
            required="major",
            actual="minor",
            subjects=["fix!: drop old session format"],
        )

    def test_bang_after_scope_requires_major(self):
        self.start_from("v2.27.0")
        self.commit("feat(api)!: rename the endpoint")

        self.assert_fails("2.28.0", required="major", actual="minor")

    def test_breaking_change_footer_requires_major(self):
        self.start_from("v2.27.0")
        self.commit("fix: change storage\n\nBREAKING CHANGE: old data is dropped")

        self.assert_fails(
            "2.27.1",
            required="major",
            actual="patch",
            subjects=["fix: change storage"],
        )

    def test_hyphenated_breaking_change_footer_requires_major(self):
        self.start_from("v2.27.0")
        self.commit("fix: change storage\n\nBREAKING-CHANGE: old data is dropped")

        self.assert_fails("2.28.0", required="major", actual="minor")

    def test_breaking_change_footer_among_other_body_lines_requires_major(self):
        self.start_from("v2.27.0")
        self.commit("fix: change storage\n\nSome context.\n\nBREAKING CHANGE: gone\nRefs: #12")

        self.assert_fails("2.28.0", required="major")

    def test_breaking_words_in_the_middle_of_a_line_do_not_count(self):
        self.start_from("v2.27.0")
        self.commit("fix: change storage\n\nThis is not a BREAKING CHANGE: just prose")

        self.assert_passes("2.27.1")

    def test_major_passes_when_breaking(self):
        self.start_from("v2.27.0")
        self.commit("feat!: new account model")

        self.assert_passes("3.0.0")

    def test_merge_commits_are_not_counted(self):
        self.start_from("v2.27.0")
        self.git("checkout", "-q", "-b", "side")
        self.commit("fix: small thing")
        self.git("checkout", "-q", "main")
        self.commit("chore: on main")
        self.git("merge", "-q", "--no-ff", "side", "-m", "feat!: merge of side")

        self.assert_passes("2.27.1")

    # --- exact next version ---

    def test_skipped_minor_fails(self):
        self.start_from("v2.27.0")
        self.commit("feat: add reactions")

        self.assert_fails("2.29.0")

    def test_skipped_patch_fails(self):
        self.start_from("v2.27.0")
        self.commit("fix: crash")

        self.assert_fails("2.27.2")

    def test_skipped_major_fails(self):
        self.start_from("v2.27.0")
        self.commit("fix!: break")

        self.assert_fails("4.0.0")

    def test_minor_bump_with_non_zero_patch_fails(self):
        self.start_from("v2.27.0")
        self.commit("feat: add reactions")

        self.assert_fails("2.28.1")

    def test_major_bump_with_non_zero_minor_fails(self):
        self.start_from("v2.27.0")
        self.commit("fix!: break")

        self.assert_fails("3.1.0")

    # --- version string ---

    def test_leading_v_is_accepted(self):
        self.start_from("v2.27.0")
        self.commit("fix: crash")

        self.assert_passes("v2.27.1")

    def test_rc_suffix_is_ignored(self):
        self.start_from("v2.27.0")
        self.commit("feat: add reactions")

        self.assert_passes("v2.28.0-rc01")
        self.assert_fails("v2.27.1-rc01", required="minor", actual="patch")

    def test_nightly_suffix_is_ignored(self):
        self.start_from("v2.27.0")
        self.commit("feat: add reactions")

        self.assert_passes("2.28.0-nightly.202612101538")
        self.assert_fails("2.27.1-nightly.202612101538", required="minor")

    def test_bad_version_strings_fail_with_an_error(self):
        self.start_from("v2.27.0")
        for bad in ("2.27", "abc", "2.27.x", "", "v2.27.1.4"):
            with self.subTest(version=bad):
                result = self.run_script(bad)
                self.assertNotEqual(result.returncode, 0, self.output(result))
                self.assertIn("::error::", self.output(result))

    # --- which tag is the previous release ---

    def test_tag_without_v_prefix_is_the_previous_release(self):
        self.start_from("2.27.0")
        self.commit("feat: add reactions")

        self.assert_fails("2.27.1", required="minor")

    def test_highest_stable_tag_wins_by_version_order(self):
        self.start_from("v2.9.0")
        self.commit("fix: a")
        self.release("v2.10.0")
        self.commit("feat: after 2.10.0")

        result = self.assert_passes("2.11.0")

        self.assertIn("v2.10.0", result.stdout)

    def test_rc_tag_is_not_the_previous_release(self):
        self.start_from("v2.27.0")
        self.commit("feat: add reactions")
        self.release("v2.28.0-rc01")
        self.commit("fix: after the rc")

        # Counted from v2.27.0, not from the rc: the feat still requires minor.
        self.assert_fails("2.27.1", required="minor", actual="patch")
        self.assert_passes("2.28.0")

    def test_nightly_tag_is_not_the_previous_release(self):
        self.start_from("v2.27.0")
        self.commit("feat: add reactions")
        self.release("v2.27.1-nightly.202612100100")
        self.commit("fix: after the nightly")

        self.assert_fails("2.27.1", required="minor", actual="patch")

    def test_tag_not_reachable_from_ref_is_not_the_previous_release(self):
        self.start_from("v2.27.0")
        self.git("checkout", "-q", "-b", "other")
        self.commit("chore: other line")
        self.release("v2.28.0")
        self.git("checkout", "-q", "main")
        self.commit("feat: add reactions")

        self.assert_fails("2.27.1", required="minor", actual="patch")

    def test_previous_release_must_be_lower_than_the_version(self):
        self.start_from("v2.27.0")
        self.commit("feat: add reactions")
        self.release("v2.28.0")
        self.commit("fix: later")

        # Releasing 2.27.1: the previous release is 2.27.0, not 2.28.0.
        self.assert_fails("2.27.1", required="minor", actual="patch")

    def test_success_prints_previous_tag_required_and_actual_bump(self):
        self.start_from("v2.27.0")
        self.commit("fix: crash")

        result = self.assert_passes("2.28.0")

        self.assertIn("v2.27.0", result.stdout)
        self.assertIn("patch", result.stdout)
        self.assertIn("minor", result.stdout)

    def test_previous_release_is_the_highest_version_whatever_its_prefix(self):
        self.start_from("v2.30.0")
        self.commit("fix: a")
        self.release("2.31.0")
        self.commit("fix: b")

        result = self.assert_passes("2.32.0")

        self.assertIn("2.31.0", result.stdout)
        self.assertNotIn("v2.30.0", result.stdout)

    def test_unprefixed_tag_above_a_prefixed_one_is_a_valid_patch_base(self):
        self.start_from("v2.27.0")
        self.commit("fix: a")
        self.release("2.28.0")
        self.commit("fix: b")

        self.assert_passes("2.28.1")

    def test_no_previous_stable_tag_fails_with_a_message_about_tags(self):
        self.commit("feat: everything")
        self.release("v1.0.0-rc01", "v1.0.0-nightly.202601010100")

        result = self.assert_fails("1.0.0")

        errors = " ".join(l for l in self.output(result).splitlines() if "::error::" in l)
        self.assertIn("tag", errors.lower())

    def test_no_tag_at_all_fails_instead_of_passing_silently(self):
        self.commit("feat: everything")

        self.assert_fails("1.0.0")

    # --- the error names the version to set ---

    def test_too_small_bump_names_the_minimal_minor_version(self):
        self.start_from("v2.27.0")
        self.commit("feat: add reactions")

        self.assert_fails("2.27.1", required="2.28.0")

    def test_too_small_bump_names_the_minimal_major_version(self):
        self.start_from("v2.27.0")
        self.commit("fix!: break")

        self.assert_fails("2.28.0", required="3.0.0")

    # --- ref ---

    def test_commits_after_ref_are_not_counted(self):
        self.start_from("v2.27.0")
        self.commit("fix: crash")
        checked = self.git("rev-parse", "HEAD")
        self.commit("feat: not part of this release")

        self.assert_passes("2.27.1", checked)
        self.assert_fails("2.27.1", "HEAD", required="minor", actual="patch")

    def test_ref_defaults_to_head(self):
        self.start_from("v2.27.0")
        self.commit("feat: add reactions")

        self.assert_fails("2.27.1", required="minor")


if __name__ == "__main__":
    unittest.main()
