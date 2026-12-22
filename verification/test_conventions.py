from pathlib import Path
import sys
import unittest


ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

from conventions import parse_commit, reject_closing_references, valid_worker_branch, worker_branch


class WorkerBranchTests(unittest.TestCase):
    def test_branch_kind_defaults_follow_the_task_type(self):
        defaults = (
            ("type: feature", "feat"),
            ("type: bug", "fix"),
            ("type: infrastructure", "chore"),
            ("type: documentation", "docs"),
            ("type: review", "test"),
            ("status: ready", "chore"),
        )
        for label, kind in defaults:
            with self.subTest(label=label):
                branch = worker_branch("74", "Load PNG and JPEG textures", ("task", label))
                self.assertRegex(branch, rf"^codex/{kind}/74-load-png-and-jpeg-textures-[a-f0-9]{{8}}$")

    def test_explicit_branch_kind_overrides_the_issue_label(self):
        for kind in ("feat", "fix", "perf", "refactor", "test", "docs", "build", "ci", "chore", "revert"):
            with self.subTest(kind=kind):
                branch = worker_branch("74", "Load textures", ("type: feature",), kind)
                self.assertTrue(branch.startswith(f"codex/{kind}/74-load-textures-"))
        with self.assertRaisesRegex(ValueError, "Choose from"):
            worker_branch("74", "Load textures", ("type: feature",), "feature")

    def test_issue_numbers_must_be_canonical_positive_decimals(self):
        for issue in ("0", "074", "#74", "T-074", "+74", "74 ", "７４", ""):
            with self.subTest(issue=issue), self.assertRaisesRegex(ValueError, "positive GitHub issue number"):
                worker_branch(issue, "Load textures", ())

    def test_titles_become_bounded_ascii_slugs_with_a_fallback(self):
        examples = (
            (" Éclair / DÉJÀ_view? ", "eclair-deja-view"),
            ("𝐏𝐍𝐆 textures", "png-textures"),
            ("東京 !!!", "task"),
            ("", "task"),
            ("A" * 47 + " / More", "a" * 47),
            ("A" * 60, "a" * 48),
        )
        for title, slug in examples:
            with self.subTest(title=title):
                branch = worker_branch("88", title, ())
                self.assertRegex(branch, rf"^codex/chore/88-{slug}-[a-f0-9]{{8}}$")
                self.assertTrue(valid_worker_branch(branch, "88"))

    def test_repeated_assignments_do_not_share_a_fixed_branch_name(self):
        branches = {worker_branch("74", "Load textures", ("type: feature",)) for _ in range(3)}
        self.assertGreater(len(branches), 1)

    def test_validation_requires_the_assigned_issue_and_exact_managed_format(self):
        self.assertTrue(valid_worker_branch("codex/feat/74-load-textures-a3f29c81", "74"))
        self.assertFalse(valid_worker_branch("codex/feat/74-load-textures-a3f29c81", "074"))
        for branch in (
            "codex/feat/147-load-textures-a3f29c81",
            "codex/feat/074-load-textures-a3f29c81",
            "codex/feat/0-load-textures-a3f29c81",
            "codex/feature/74-load-textures-a3f29c81",
            "codex/74-load-textures-a3f29c81",
            "refs/heads/codex/feat/74-load-textures-a3f29c81",
            "codex/feat/74--a3f29c81",
            "codex/feat/74-load--textures-a3f29c81",
            "codex/feat/74-load-texturés-a3f29c81",
            "codex/feat/74-load-textures-A3F29C81",
            "codex/feat/74-load-textures-a3f29c8",
            "codex/feat/74-load-textures-a3f29c81\n",
            f"codex/feat/74-{'a' * 49}-a3f29c81",
        ):
            with self.subTest(branch=branch):
                self.assertFalse(valid_worker_branch(branch, "74"))


class CommitConventionTests(unittest.TestCase):
    def test_commit_exposes_the_subject_fields_and_accepts_neutral_references(self):
        commit = parse_commit(
            "fix(render-2d): clip rectangles to the target (#88)\r\n\r\n"
            "Refs: #42, other/repo#51, https://github.com/other/repo/issues/55\r\n",
            "88",
        )
        self.assertEqual(
            (commit.kind, commit.scope, commit.description, commit.issue, commit.breaking),
            ("fix", "render-2d", "clip rectangles to the target", "88", False),
        )
        with self.assertRaises(AttributeError):
            commit.issue = "42"

    def test_all_managed_commit_kinds_accept_a_scoped_subject(self):
        for kind in ("feat", "fix", "perf", "refactor", "test", "docs", "build", "ci", "chore", "revert"):
            with self.subTest(kind=kind):
                commit = parse_commit(f"{kind}(renderer): update frame handling (#88)")
                self.assertEqual(commit.kind, kind)

    def test_breaking_marker_and_both_footer_spellings_are_recognized(self):
        for message in (
            "feat(api)!: require a renderer (#88)",
            "feat(api): require a renderer (#88)\n\nDocument the new API.\n\nBREAKING CHANGE: renderer is required",
            "feat(api): require a renderer (#88)\n\nRefs: #42\nBREAKING-CHANGE: renderer is required",
            "feat(api): require a renderer (#88)\n\nBREAKING CHANGE:\n  Pass a renderer to draw.",
            "feat(api): require a renderer (#88)\n\nBREAKING-CHANGE:",
        ):
            with self.subTest(message=message):
                self.assertTrue(parse_commit(message).breaking)
        commit = parse_commit("docs(api): explain BREAKING CHANGE: notes (#88)\n\nUse the BREAKING CHANGE: footer.")
        self.assertFalse(commit.breaking)

    def test_invalid_subjects_give_the_required_format(self):
        for message in (
            "",
            "\nfeat(api): add textures (#88)",
            "Feat(api): add textures (#88)",
            "style(api): add textures (#88)",
            "feat: add textures (#88)",
            "feat(Render): add textures (#88)",
            "feat(render_2d): add textures (#88)",
            "feat(render--2d): add textures (#88)",
            "feat(api):add textures (#88)",
            "feat(api):  add textures (#88)",
            "feat(api):  (#88)",
            "feat(api): add textures",
            "feat(api): add textures (#0)",
            "feat(api): add textures (#088)",
            "feat(api): add textures (#８８)",
            "feat(api): add textures (#88) ",
            "feat(api): add textures\n\nRefs: #88",
        ):
            with self.subTest(message=message), self.assertRaisesRegex(ValueError, "commit subject"):
                parse_commit(message)

    def test_commit_must_reference_the_assigned_issue(self):
        with self.assertRaisesRegex(ValueError, "assigned issue #88.*#42"):
            parse_commit("feat(api): add textures (#42)", "88")

    def test_closing_references_are_rejected_in_the_subject_and_body(self):
        for reference in (
            "Close #55",
            "CLOSES: #55",
            "closed:owner/repo#55",
            "Fix #55",
            "Fixes GH-55",
            "FiXeS octo-org/texture_io#55",
            "fixed\t#55",
            "resolve #55",
            "Resolves: https://github.com/octo-org/texture.io/issues/55",
            "RESOLVED <https://github.com/octo-org/texture.io/issues/55>",
        ):
            for message in (
                f"feat(api): {reference} (#88)",
                f"feat(api): add textures (#88)\n\nSee the notes. {reference}",
            ):
                with self.subTest(message=message), self.assertRaisesRegex(ValueError, "neutral 'Refs:'"):
                    parse_commit(message)

    def test_reference_check_can_validate_a_merge_commit(self):
        reject_closing_references("Merge candidate for #88\n\nRefs: #42")
        with self.assertRaisesRegex(ValueError, "closing reference"):
            reject_closing_references("Merge candidate for #88\n\nCloses: #42")

    def test_required_issue_suffix_is_neutral_after_an_ordinary_use_of_fix(self):
        commit = parse_commit("fix(api): backport the texture fix (#88)")
        self.assertEqual(commit.description, "backport the texture fix")
