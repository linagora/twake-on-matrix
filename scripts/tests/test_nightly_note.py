#!/usr/bin/env python3

import json
import re
import sys
import unittest
from unittest import mock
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
    def __init__(self, runs, jobs, run_id=None, fallback="v0"):
        self._runs, self._jobs, self.change_calls = runs, jobs, []
        self.run_id, self.fallback = run_id, fallback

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
        return "- the change"

    def send(self, txn, content):
        self.sent.append((txn, content))
        return {"event_id": "$e"}

    def go(self, gh, tag="v1-nightly.3"):
        return nn.announce(tag, gh, self.ask, self.send)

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
        self.assertIn("- the change", self.sent[0][1]["body"].splitlines())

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
            nn.announce("v1-nightly.1", gh, lambda s, u: " ", self.send)
        self.assertEqual(self.sent, [])


class TxnDependsOnStoresReached(unittest.TestCase):
    def setUp(self):
        self.sent = []

    def send(self, txn, content):
        self.sent.append(txn)
        return {"event_id": "$e"}

    def go(self, gh):
        nn.announce("v1-nightly.1", gh, lambda s, u: "## n", self.send)

    def test_a_rerun_reaching_more_stores_is_not_swallowed_as_a_duplicate(self):
        gh = FakeGH([run(1, "v1-nightly.1")], {1: AND_OK})
        self.go(gh)
        gh._jobs = {1: AND_OK + IOS_OK}
        self.go(gh)
        self.assertNotEqual(self.sent[0], self.sent[1])
        for txn in self.sent:
            self.assertRegex(txn, r"^[A-Za-z0-9._~-]+$")

    def test_an_identical_rerun_keeps_the_same_txn_id(self):
        gh = FakeGH([run(1, "v1-nightly.1")], {1: AND_OK + IOS_OK})
        self.go(gh)
        self.go(gh)
        self.assertEqual(self.sent[0], self.sent[1])


class SameTagRunsAreNeverBases(unittest.TestCase):
    def jobs_of(self, jobs):
        return lambda run_id: jobs[run_id]

    def test_an_older_dispatch_of_the_same_tag_is_skipped_for_the_previous_nightly(self):
        runs = [run(5, "v1-nightly.3"), run(4, "v1-nightly.3"), run(3, "v1-nightly.2")]
        got = nn.bases(runs, self.jobs_of({4: AND_OK, 3: AND_OK}), "v1-nightly.3", "v0")
        self.assertEqual(got["android"], "v1-nightly.2")

    def test_same_tag_runs_around_the_current_one_never_become_a_base(self):
        runs = [run(6, "v1-nightly.3"), run(5, "v1-nightly.3"), run(4, "v1-nightly.3"), run(1, "v1-nightly.1")]
        jobs = {5: IOS_OK + AND_OK, 4: IOS_OK + AND_OK, 1: IOS_OK}
        got = nn.bases(runs, self.jobs_of(jobs), "v1-nightly.3", "v0")
        self.assertEqual(got, {"ios": "v1-nightly.1", "android": "v0"})


class BaseIsTheGreatestStampBelowTheTag(unittest.TestCase):
    N0 = "v2.31.0-nightly.202612140100"
    N1 = "v2.31.0-nightly.202612150100"
    N2 = "v2.31.0-nightly.202612160100"

    def jobs_of(self, jobs):
        return lambda run_id: jobs[run_id]

    def test_a_redispatch_of_the_tag_does_not_let_a_newer_nightly_become_the_base(self):
        runs = [run(6, self.N1), run(5, self.N2), run(4, self.N1), run(3, self.N0)]
        jobs = {5: AND_OK, 4: AND_OK, 3: AND_OK}
        got = nn.bases(runs, self.jobs_of(jobs), self.N1, "v0")
        self.assertEqual(got["android"], self.N0)

    def test_the_newer_nightly_between_redispatches_is_the_base_of_a_later_tag(self):
        runs = [run(7, self.N2), run(6, self.N0), run(5, self.N1), run(4, self.N0)]
        jobs = {6: AND_OK, 5: AND_OK, 4: AND_OK}
        got = nn.bases(runs, self.jobs_of(jobs), self.N2, "v0")
        self.assertEqual(got["android"], self.N1)

    def test_run_order_does_not_matter_the_greatest_lower_stamp_wins(self):
        runs = [run(1, self.N1), run(3, self.N0), run(2, self.N2)]
        jobs = {1: IOS_OK, 3: IOS_OK, 2: IOS_OK}
        got = nn.bases(runs, self.jobs_of(jobs), self.N2, "v0")
        self.assertEqual(got["ios"], self.N1)

    def test_only_newer_nightlies_means_the_fallback(self):
        runs = [run(2, self.N2), run(1, self.N1)]
        got = nn.bases(runs, self.jobs_of({2: IOS_OK, 1: IOS_OK}), self.N0, "v0")
        self.assertEqual(got, {"ios": "v0", "android": "v0"})


class MalformedNightlyTagsAreSkipped(unittest.TestCase):
    N0 = "v2.31.0-nightly.202612140100"
    N1 = "v2.31.0-nightly.202612150100"
    N2 = "v2.31.0-nightly.202612160100"

    def test_a_branch_with_nightly_in_its_name_is_not_a_candidate_and_does_not_raise(self):
        runs = [run(4, self.N2), run(3, "fix-nightly.notes"), run(2, "v1-nightly.abc"), run(1, self.N1)]
        jobs = {3: IOS_OK, 2: IOS_OK, 1: IOS_OK}
        got = nn.bases(runs, lambda i: jobs[i], self.N2, "v0")
        self.assertEqual(got["ios"], self.N1)


class PostCarriesNoMentions(unittest.TestCase):
    def test_an_at_room_in_the_note_must_not_notify_the_room(self):
        sent = []
        nn.post("- thanks @room", "t", lambda txn, content: sent.append(content) or {"event_id": "$e"})
        self.assertEqual(sent[0]["m.mentions"], {})


class AskClaudeStopReason(unittest.TestCase):
    def answer(self, stop_reason):
        return {"stop_reason": stop_reason, "content": [{"type": "text", "text": "## note"}]}

    def ask(self, stop_reason):
        with mock.patch.object(nn, "call", return_value=self.answer(stop_reason)):
            return nn.ask_claude("key", "system", "user")

    def test_a_complete_answer_is_returned(self):
        self.assertEqual(self.ask("end_turn"), "## note")

    def test_an_answer_cut_at_max_tokens_is_refused(self):
        with self.assertRaises(RuntimeError):
            self.ask("max_tokens")

    def test_any_other_stop_reason_is_refused(self):
        for reason in ("refusal", "pause_turn", None):
            with self.subTest(reason=reason):
                with self.assertRaises(RuntimeError):
                    self.ask(reason)


class CurrentRunSelectedById(unittest.TestCase):
    def setUp(self):
        self.asked, self.sent = [], []

    def ask(self, system, user):
        self.asked.append(json.loads(user))
        return "## n"

    def send(self, txn, content):
        self.sent.append(content)
        return {"event_id": "$e"}

    def go(self, gh, run_id):
        gh.run_id = run_id
        return nn.announce("v1-nightly.1", gh, self.ask, self.send)

    def test_uses_the_stores_of_the_executing_run_not_of_the_newest_run_of_the_tag(self):
        gh = FakeGH(
            [run(6, "v1-nightly.1", "in_progress"), run(5, "v1-nightly.1")],
            {6: [], 5: IOS_OK},
        )
        self.assertEqual(self.go(gh, 5), ["ios"])
        self.assertEqual(self.asked[0]["stores"], ["TestFlight (iOS)"])
        self.assertEqual(len(self.sent), 1)

    def test_the_newest_run_is_used_when_it_is_the_executing_one(self):
        gh = FakeGH(
            [run(6, "v1-nightly.1", "in_progress"), run(5, "v1-nightly.1")],
            {6: AND_OK, 5: IOS_OK},
        )
        self.assertEqual(self.go(gh, 6), ["android"])

    def test_an_unknown_run_id_is_an_error_and_posts_nothing(self):
        gh = FakeGH([run(5, "v1-nightly.1")], {5: IOS_OK})
        with self.assertRaises(RuntimeError):
            self.go(gh, 99)
        self.assertEqual(self.sent, [])


class StoreLineAndTagWrittenByCode(unittest.TestCase):
    TITLE = "## Twake Chat mobile v1-nightly.1: what's new"

    def post_with(self, reply, jobs):
        sent = []

        def send(txn, content):
            sent.append(content)
            return {"event_id": "$e"}

        gh = FakeGH([run(1, "v1-nightly.1")], {1: jobs})
        nn.announce("v1-nightly.1", gh, lambda s, u: reply, send)
        return sent[0]["body"]

    def test_a_store_not_reached_named_by_claude_is_not_posted(self):
        reply = (
            "## Twake Chat mobile v9-wrong: what's new\n\n"
            "**Available on:** TestFlight (iOS) \u00b7 Play Store (Android)\n\n"
            "### What changes for you\n- A fix"
        )
        body = self.post_with(reply, AND_OK)
        self.assertNotIn("TestFlight", body)
        self.assertNotIn("v9-wrong", body)
        self.assertIn("**Available on:** Play Store (Android)", body.splitlines())
        self.assertIn(self.TITLE, body.splitlines())
        self.assertIn("- A fix", body)

    def test_tag_and_store_line_are_added_when_claude_omits_them(self):
        body = self.post_with("### What changes for you\n- A fix", IOS_OK + AND_OK)
        self.assertIn(self.TITLE, body.splitlines())
        self.assertIn(
            "**Available on:** TestFlight (iOS) \u00b7 Play Store (Android)", body.splitlines()
        )
        self.assertIn("- A fix", body)

    def test_the_store_line_appears_once(self):
        reply = "**Available on:** Play Store (Android)\n- A fix"
        body = self.post_with(reply, AND_OK)
        self.assertEqual(body.count("Available on:"), 1)


if __name__ == "__main__":
    unittest.main()
