#!/usr/bin/env python3

import json
import re
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import nightly_note as nn  # noqa: E402

IOS_STEP = "Release on TestFlight"
AND_STEP = "Release on Play Store internal track"


def job(name, *steps):
    return {"name": name, "steps": [{"name": n, "conclusion": c} for n, c in steps]}


IOS_OK = [job("Release on mobile (ios, xcode-27)", (IOS_STEP, "success"))]
AND_OK = [job("Release on mobile (android)", (AND_STEP, "success"))]


def run(id, tag, status="completed"):
    return {"id": id, "tag": tag, "status": status}


class StoresReached(unittest.TestCase):
    def test_ios_reached_by_a_successful_testflight_step(self):
        self.assertEqual(nn.stores_reached(IOS_OK), {"ios"})

    def test_android_reached_by_a_successful_play_store_step(self):
        self.assertEqual(nn.stores_reached(AND_OK), {"android"})

    def test_both_stores(self):
        self.assertEqual(nn.stores_reached(IOS_OK + AND_OK), {"ios", "android"})

    def test_a_failure_after_the_store_step_does_not_matter(self):
        jobs = [job("Release on mobile (ios, x)", (IOS_STEP, "success"), ("Notify", "failure"))]
        self.assertEqual(nn.stores_reached(jobs), {"ios"})

    def test_failed_or_skipped_store_step_does_not_count(self):
        jobs = [
            job("Release on mobile (ios, x)", (IOS_STEP, "failure")),
            job("Release on mobile (android)", (AND_STEP, "skipped")),
        ]
        self.assertEqual(nn.stores_reached(jobs), set())

    def test_macos_job_never_counts(self):
        jobs = [job("Release on macOS", (IOS_STEP, "success"), (AND_STEP, "success"))]
        self.assertEqual(nn.stores_reached(jobs), set())

    def test_store_step_in_the_other_stores_job_does_not_count(self):
        jobs = [
            job("Release on mobile (android)", (IOS_STEP, "success")),
            job("Release on mobile (ios, x)", (AND_STEP, "success")),
        ]
        self.assertEqual(nn.stores_reached(jobs), set())

    def test_no_jobs_reaches_nothing(self):
        self.assertEqual(nn.stores_reached([]), set())


class Bases(unittest.TestCase):
    def setUp(self):
        self.asked = []

    def jobs_of(self, jobs):
        def f(run_id):
            self.asked.append(run_id)
            return jobs[run_id]

        return f

    def test_each_store_takes_the_newest_earlier_nightly_that_reached_it(self):
        runs = [
            run(3, "v1-nightly.3"),
            run(2, "v1-nightly.2"),
            run(1, "v1-nightly.1"),
        ]
        jobs = {2: IOS_OK, 1: IOS_OK + AND_OK}
        got = nn.bases(runs, self.jobs_of(jobs), "v1-nightly.3", "v0")
        self.assertEqual(got, {"ios": "v1-nightly.2", "android": "v1-nightly.1"})

    def test_fallback_when_no_run_reached_the_store(self):
        runs = [run(2, "v1-nightly.2"), run(1, "v1-nightly.1")]
        got = nn.bases(runs, self.jobs_of({1: IOS_OK}), "v1-nightly.2", "v0")
        self.assertEqual(got, {"ios": "v1-nightly.1", "android": "v0"})

    def test_fallback_when_there_is_no_other_run(self):
        got = nn.bases([run(1, "v1-nightly.1")], self.jobs_of({}), "v1-nightly.1", "v0")
        self.assertEqual(got, {"ios": "v0", "android": "v0"})

    def test_skips_runs_not_nightly_not_completed_or_same_tag_without_asking_jobs(self):
        runs = [
            run(4, "v1-nightly.4"),
            run(3, "v1.0.0"),
            run(2, "v1-nightly.2", "in_progress"),
            run(1, "v1-nightly.1"),
        ]
        got = nn.bases(runs, self.jobs_of({1: IOS_OK + AND_OK}), "v1-nightly.4", "v0")
        self.assertEqual(got, {"ios": "v1-nightly.1", "android": "v1-nightly.1"})
        self.assertEqual(set(self.asked), {1})

    def test_a_newer_run_is_never_the_base_of_an_older_release(self):
        runs = [run(3, "v1-nightly.3"), run(2, "v1-nightly.2"), run(1, "v1-nightly.1")]
        jobs = {3: AND_OK, 2: AND_OK, 1: AND_OK}
        got = nn.bases(runs, self.jobs_of(jobs), "v1-nightly.2", "v0")
        self.assertEqual(got["android"], "v1-nightly.1")

    def test_a_failed_job_run_is_passed_over(self):
        runs = [run(3, "v1-nightly.3"), run(2, "v1-nightly.2"), run(1, "v1-nightly.1")]
        jobs = {2: [job("Release on mobile (ios, x)", (IOS_STEP, "failure"))], 1: IOS_OK}
        got = nn.bases(runs, self.jobs_of(jobs), "v1-nightly.3", "v0")
        self.assertEqual(got["ios"], "v1-nightly.1")


class NoteInput(unittest.TestCase):
    def test_json_with_tag_display_names_and_changes(self):
        data = json.loads(
            nn.note_input("v1-nightly.1", {"ios", "android"}, {"ios": ["A"], "android": ["B"]})
        )
        self.assertEqual(
            data,
            {
                "tag": "v1-nightly.1",
                "stores": ["TestFlight (iOS)", "Play Store (Android)"],
                "changes": {"TestFlight (iOS)": ["A"], "Play Store (Android)": ["B"]},
            },
        )

    def test_stores_follow_the_fixed_order_whatever_the_input_order(self):
        data = json.loads(nn.note_input("t", ["android", "ios"], {"ios": [], "android": []}))
        self.assertEqual(data["stores"], ["TestFlight (iOS)", "Play Store (Android)"])

    def test_only_given_stores_appear(self):
        data = json.loads(nn.note_input("t", ["android"], {"android": ["B"]}))
        self.assertEqual(data["stores"], ["Play Store (Android)"])
        self.assertEqual(data["changes"], {"Play Store (Android)": ["B"]})


class Draft(unittest.TestCase):
    def test_returns_the_stripped_answer_and_sends_the_json_as_user_text(self):
        calls = []

        def ask(system, user):
            calls.append((system, user))
            return "\n  ## Note\n- x \n\n"

        out = nn.draft("t", ["ios"], {"ios": ["A"]}, ask)
        self.assertEqual(out, "## Note\n- x")
        self.assertEqual(len(calls), 1)
        self.assertTrue(calls[0][0].strip())
        self.assertEqual(calls[0][1], nn.note_input("t", ["ios"], {"ios": ["A"]}))

    def test_empty_or_blank_answer_is_an_error(self):
        for text in ("", "  \n\t"):
            with self.subTest(text=repr(text)):
                with self.assertRaises(RuntimeError):
                    nn.draft("t", ["ios"], {"ios": []}, lambda s, u: text)


class Post(unittest.TestCase):
    def setUp(self):
        self.sent = []

    def send(self, txn, content):
        self.sent.append((txn, content))
        return {"event_id": "$event1"}

    def test_returns_the_event_id(self):
        self.assertEqual(nn.post("hi", "v1-nightly.1", self.send), "$event1")

    def test_same_tag_same_txn_id_other_tag_other_txn_id(self):
        nn.post("a", "v1-nightly.1", self.send)
        nn.post("b", "v1-nightly.1", self.send)
        nn.post("c", "v1-nightly.2", self.send)
        self.assertEqual(self.sent[0][0], self.sent[1][0])
        self.assertNotEqual(self.sent[0][0], self.sent[2][0])

    def test_txn_id_is_safe_in_a_url_path(self):
        nn.post("a", "v2.31.0-nightly.202612160100/../x y?", self.send)
        self.assertRegex(self.sent[0][0], r"^[A-Za-z0-9._~-]+$")

    def test_content_is_a_formatted_text_message(self):
        nn.post("## Title\n\n- item one\n- item two", "t", self.send)
        content = self.sent[0][1]
        self.assertEqual(content["msgtype"], "m.text")
        self.assertEqual(content["body"], "## Title\n\n- item one\n- item two")
        self.assertEqual(content["format"], "org.matrix.custom.html")
        html = content["formatted_body"]
        self.assertRegex(html, r"<h2>\s*Title\s*</h2>")
        self.assertEqual(len(re.findall(r"<li>", html)), 2)
        self.assertIn("item one", html)

    def test_script_in_the_text_is_escaped(self):
        nn.post("- <script>alert(1)</script>", "t", self.send)
        html = self.sent[0][1]["formatted_body"]
        self.assertNotIn("<script", html)
        self.assertIn("&lt;script", html)


class FakeGH:
    def __init__(self, runs, jobs):
        self._runs, self._jobs, self.change_calls = runs, jobs, []

    def runs(self):
        return self._runs

    def jobs(self, run_id):
        return self._jobs[run_id]

    def changes(self, base, tag):
        self.change_calls.append((base, tag))
        return [f"{base}..{tag}"]


class Announce(unittest.TestCase):
    def setUp(self):
        self.asked, self.sent = [], []

    def ask(self, system, user):
        self.asked.append(json.loads(user))
        return "## the note"

    def send(self, txn, content):
        self.sent.append((txn, content))
        return {"event_id": "$e"}

    def go(self, gh, tag="v1-nightly.3"):
        return nn.announce(tag, gh, self.ask, self.send, "v0")

    def test_no_store_reached_posts_nothing_and_returns_none(self):
        gh = FakeGH([run(1, "v1-nightly.1")], {1: [job("Release on mobile (ios, x)", (IOS_STEP, "failure"))]})
        self.assertIsNone(self.go(gh, "v1-nightly.1"))
        self.assertEqual(self.sent, [])
        self.assertEqual(self.asked, [])

    def test_base_of_a_store_is_the_last_earlier_nightly_that_reached_it(self):
        gh = FakeGH(
            [run(3, "v1-nightly.3"), run(2, "v1-nightly.2"), run(1, "v1-nightly.1")],
            {3: AND_OK, 2: IOS_OK, 1: IOS_OK + AND_OK},
        )
        self.assertEqual(self.go(gh), ["android"])
        self.assertEqual(gh.change_calls, [("v1-nightly.1", "v1-nightly.3")])
        self.assertEqual(self.asked[0]["stores"], ["Play Store (Android)"])
        self.assertEqual(
            self.asked[0]["changes"], {"Play Store (Android)": ["v1-nightly.1..v1-nightly.3"]}
        )
        self.assertEqual(len(self.sent), 1)
        self.assertEqual(self.sent[0][1]["body"], "## the note")

    def test_both_stores_each_with_its_own_base_and_posted_in_steps_order(self):
        gh = FakeGH(
            [run(3, "v1-nightly.3"), run(2, "v1-nightly.2")],
            {3: AND_OK + IOS_OK, 2: IOS_OK},
        )
        self.assertEqual(self.go(gh), ["ios", "android"])
        self.assertEqual(
            self.asked[0]["changes"],
            {
                "TestFlight (iOS)": ["v1-nightly.2..v1-nightly.3"],
                "Play Store (Android)": ["v0..v1-nightly.3"],
            },
        )
        self.assertEqual(len(self.sent), 1)

    def test_first_nightly_uses_the_fallback_base(self):
        gh = FakeGH([run(1, "v1-nightly.1")], {1: IOS_OK})
        self.assertEqual(self.go(gh, "v1-nightly.1"), ["ios"])
        self.assertEqual(gh.change_calls, [("v0", "v1-nightly.1")])

    def test_rerun_posts_with_the_same_txn_id(self):
        gh = FakeGH([run(1, "v1-nightly.1")], {1: IOS_OK})
        self.go(gh, "v1-nightly.1")
        self.go(gh, "v1-nightly.1")
        self.assertEqual(self.sent[0][0], self.sent[1][0])

    def test_empty_draft_posts_nothing_and_raises(self):
        gh = FakeGH([run(1, "v1-nightly.1")], {1: IOS_OK})
        with self.assertRaises(RuntimeError):
            nn.announce("v1-nightly.1", gh, lambda s, u: " ", self.send, "v0")
        self.assertEqual(self.sent, [])


if __name__ == "__main__":
    unittest.main()
