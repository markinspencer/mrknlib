import json
import os
from pathlib import Path
import sys
import unittest

import test_workflow


class RetentionTest(unittest.TestCase):
    def setUp(self):
        self.fixture = test_workflow.WorkflowTest()
        self.addCleanup(self.fixture.doCleanups)
        self.fixture.setUp()

    def ready_to_retire(self, job):
        self.fixture.queue(self.fixture.commit_output(Path(job["checkout"])))
        candidate = self.fixture.workflow("prepare", "11")
        self.fixture.workflow("check", candidate["sha"])
        self.fixture.git("merge", "--ff-only", candidate["sha"])
        self.fixture.complete_first_task()
        return candidate

    def primary_run(self, issue="11"):
        return self.fixture.repo / "verification" / "runs" / f"issue-{issue}"

    def queue_file(self):
        directory = Path(self.fixture.git("rev-parse", "--absolute-git-dir"))
        return directory / "mrknlib-workflow" / "queue.json"

    def write(self, path, data=b"abc"):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
        return path

    def test_completed_retirement_removes_disposable_files(self):
        primary = self.primary_run() / "discard-on-retire"
        intermediate = self.write(primary / "temporary.bin", b"first build")
        jobs = self.fixture.dispatch("11", "12")
        job = jobs["11"]
        worker_run = Path(job["runs"])
        worker = worker_run / "discard-on-retire"
        self.assertFalse(worker.exists())
        self.write(worker / "nested" / "temporary.bin")
        intermediate.write_bytes(b"12")
        preserved = [
            self.write(worker_run / "evidence.txt"),
            self.write(self.primary_run() / "comparison" / "evidence.txt"),
            self.write(Path(job["build"]) / "generated.bin"),
            self.write(Path(jobs["12"]["runs"]) / "discard-on-retire" / "active.bin"),
            self.write(self.primary_run("12") / "discard-on-retire" / "active.bin"),
            self.write(self.fixture.repo / "verification/runs/other/discard-on-retire/other.bin"),
        ]
        self.ready_to_retire(job)
        result = self.fixture.workflow("retire", "11")
        self.assertEqual(result["cleanup"]["skipped"], [])
        self.assertFalse(worker.exists())
        self.assertFalse(primary.exists())
        self.assertIn("No assignment for 11", self.fixture.workflow("retire", "11", succeeds=False))
        for path in preserved:
            self.assertEqual(path.read_bytes(), b"abc")
        self.assertEqual(job["scratch"], str(worker))
        self.assertEqual(result["retired"], job["branch"])
        self.assertEqual((result["cleanup"]["files"], result["cleanup"]["bytes"]), (2, 5))
        self.assertEqual(set(self.fixture.workflow("status")["jobs"]), {"12"})

    def test_preview_reports_queued_scratch_without_changing_work(self):
        job = self.fixture.dispatch("11")["11"]
        worker = self.write(Path(job["scratch"]) / "temporary.bin")
        primary = self.write(self.primary_run() / "discard-on-retire" / "temporary.bin", b"1234")
        self.assertIn("Record completion", self.fixture.workflow("retire", "11", succeeds=False))
        self.assertEqual(worker.read_bytes(), b"abc")
        self.assertEqual(primary.read_bytes(), b"1234")

        self.fixture.queue(self.fixture.commit_output(Path(job["checkout"])))
        state = self.queue_file().read_bytes()
        issues = self.fixture.issues.read_bytes()
        refs = self.fixture.git("show-ref")
        lock = self.queue_file().with_name("lock")
        lock.unlink()
        preview = self.fixture.workflow("retire", "11", "--dry-run")
        self.assertTrue(preview["dry_run"])
        self.assertEqual(preview["cleanup"], {
            "files": 2, "bytes": 7, "roots": [str(worker.parent), str(primary.parent)], "skipped": [],
        })
        self.assertEqual(self.queue_file().read_bytes(), state)
        self.assertEqual(self.fixture.issues.read_bytes(), issues)
        self.assertEqual(self.fixture.git("show-ref"), refs)
        self.assertFalse(lock.exists())
        self.assertEqual(worker.read_bytes(), b"abc")
        self.assertEqual(primary.read_bytes(), b"1234")

    def test_run_and_nested_pins_preserve_their_whole_scratch_roots(self):
        job = self.fixture.dispatch("11")["11"]
        worker = self.write(Path(job["scratch"]) / "temporary.bin")
        primary = self.write(self.primary_run() / "discard-on-retire" / "temporary.bin")
        worker_pin = self.write(Path(job["runs"]) / ".keep", b"")
        primary_pin = self.write(primary.parent / "nested" / ".keep", b"")
        self.ready_to_retire(job)
        result = self.fixture.workflow("retire", "11")["cleanup"]
        self.assertEqual((result["files"], result["bytes"]), (0, 0))
        self.assertEqual({skip["path"] for skip in result["skipped"]}, {str(worker.parent), str(primary.parent)})
        self.assertEqual(worker.read_bytes(), b"abc")
        self.assertEqual(primary.read_bytes(), b"abc")
        self.assertEqual(worker_pin.read_bytes(), b"")
        self.assertEqual(primary_pin.read_bytes(), b"")

    def link_directory(self, link, target):
        if os.name == "nt":
            result = self.fixture.run_command(("cmd.exe", "/d", "/c", "mklink", "/j", link, target))
            self.assertEqual(result.returncode, 0, result.stderr)
        else:
            link.symlink_to(target, target_is_directory=True)

    def test_links_in_scratch_or_its_ancestors_preserve_their_targets(self):
        job = self.fixture.dispatch("11")["11"]
        worker = self.write(Path(job["scratch"]) / "temporary.bin")
        outside = self.write(self.fixture.home / "outside" / "discard-on-retire" / "durable.bin")
        self.link_directory(worker.parent / "linked", outside.parent)
        primary = self.primary_run()
        primary.parent.mkdir(parents=True)
        self.link_directory(primary, outside.parent.parent)
        self.ready_to_retire(job)
        result = self.fixture.workflow("retire", "11")["cleanup"]
        self.assertEqual((result["files"], result["bytes"]), (0, 0))
        self.assertEqual({skip["path"] for skip in result["skipped"]},
                         {str(worker.parent), str(primary / "discard-on-retire")})
        self.assertEqual(outside.read_bytes(), b"abc")
        self.assertEqual(worker.read_bytes(), b"abc")
        self.assertEqual((worker.parent / "linked" / "durable.bin").read_bytes(), b"abc")
        self.assertEqual((primary / "discard-on-retire" / "durable.bin").read_bytes(), b"abc")

    def test_hardlink_skips_only_the_affected_root(self):
        job = self.fixture.dispatch("11")["11"]
        worker = self.write(Path(job["scratch"]) / "temporary.bin")
        evidence = self.write(Path(job["runs"]) / "evidence.bin")
        hardlink = worker.parent / "alias.bin"
        os.link(evidence, hardlink)
        primary = self.write(self.primary_run() / "discard-on-retire" / "temporary.bin")
        self.ready_to_retire(job)
        result = self.fixture.workflow("retire", "11")["cleanup"]
        self.assertEqual((result["files"], result["bytes"]), (1, 3))
        self.assertEqual([skip["path"] for skip in result["skipped"]], [str(worker.parent)])
        self.assertEqual(evidence.read_bytes(), b"abc")
        self.assertEqual(hardlink.read_bytes(), b"abc")
        self.assertEqual(worker.read_bytes(), b"abc")
        self.assertFalse(primary.exists())

    def test_missing_or_mistargeted_worker_receipt_preserves_both_roots(self):
        job = self.fixture.dispatch("11")["11"]
        worker = self.write(Path(job["scratch"]) / "temporary.bin")
        primary = self.write(self.primary_run() / "discard-on-retire" / "temporary.bin")
        unrelated = self.write(self.fixture.home / "other" / "discard-on-retire" / "other.bin")
        self.ready_to_retire(job)

        queue_file = self.queue_file()
        state = json.loads(queue_file.read_bytes())
        receipt = state["jobs"]["11"]
        receipt["runs"], receipt["scratch"] = str(unrelated.parent.parent), str(unrelated.parent)
        queue_file.write_text(json.dumps(state), encoding="utf-8")
        result = self.fixture.workflow("retire", "11", "--dry-run")["cleanup"]
        self.assertEqual((result["files"], result["bytes"], result["roots"]), (0, 0, []))
        self.assertEqual(len(result["skipped"]), 1)

        receipt["runs"] = job["runs"]
        receipt["scratch"] = str(worker.parent.parent / "subfolder" / ".." / "discard-on-retire")
        queue_file.write_text(json.dumps(state), encoding="utf-8")
        result = self.fixture.workflow("retire", "11", "--dry-run")["cleanup"]
        self.assertEqual((result["files"], result["bytes"], result["roots"]), (0, 0, []))
        self.assertEqual(len(result["skipped"]), 1)

        del receipt["scratch"]
        queue_file.write_text(json.dumps(state), encoding="utf-8")
        result = self.fixture.workflow("retire", "11")["cleanup"]
        self.assertEqual((result["files"], result["bytes"], result["roots"]), (0, 0, []))
        self.assertEqual(len(result["skipped"]), 1)
        for path in (worker, primary, unrelated):
            self.assertEqual(path.read_bytes(), b"abc")

    @unittest.skipUnless(os.name == "nt", "Windows open-file replacement")
    def test_failed_queue_save_preserves_scratch_until_retirement_can_finish(self):
        job = self.fixture.dispatch("11")["11"]
        worker = self.write(Path(job["scratch"]) / "temporary.bin")
        primary = self.write(self.primary_run() / "discard-on-retire" / "temporary.bin")
        self.ready_to_retire(job)
        queue_file = self.queue_file()
        before = queue_file.read_bytes()
        with queue_file.open("rb"):
            self.fixture.workflow("retire", "11", succeeds=False)
            self.assertEqual(queue_file.read_bytes(), before)
        self.assertEqual(worker.read_bytes(), b"abc")
        self.assertEqual(primary.read_bytes(), b"abc")

        result = self.fixture.workflow("retire", "11")["cleanup"]
        self.assertEqual(result["skipped"], [])
        self.assertEqual((result["files"], result["bytes"]), (2, 6))
        self.assertFalse(worker.exists())
        self.assertFalse(primary.exists())

    def test_scratch_changed_during_retirement_is_preserved(self):
        job = self.fixture.dispatch("11")["11"]
        worker = self.write(Path(job["scratch"]) / "temporary.bin")
        primary = self.write(self.primary_run() / "discard-on-retire" / "temporary.bin")
        self.ready_to_retire(job)
        before = worker.stat()
        edit = self.fixture.home / "restore-time.py"
        edit.write_text(
            "import os\n"
            "from pathlib import Path\n"
            "import sys\n"
            "path = Path(sys.argv[1])\n"
            "before = path.stat()\n"
            "path.write_bytes(b'xyz')\n"
            "os.utime(path, ns=(before.st_atime_ns, before.st_mtime_ns))\n",
            encoding="utf-8",
        )
        preview = self.fixture.workflow("retire", "11", "--dry-run")["cleanup"]
        self.assertEqual((preview["files"], preview["bytes"], preview["skipped"]), (2, 6, []))
        hook = self.queue_file().parents[1] / "hooks" / "reference-transaction"
        hook.write_text(
            '#!/bin/sh\n'
            'test "$1" != committed || "$MRKNLIB_TEST_PYTHON" -B "$MRKNLIB_TEST_EDIT" "$MRKNLIB_TEST_SCRATCH"\n',
            encoding="utf-8", newline="\n",
        )
        hook.chmod(0o755)
        self.fixture.env.update(MRKNLIB_TEST_PYTHON=Path(sys.executable).as_posix(),
                                MRKNLIB_TEST_EDIT=edit.as_posix(), MRKNLIB_TEST_SCRATCH=worker.as_posix())
        result = self.fixture.workflow("retire", "11")["cleanup"]
        self.assertEqual(worker.read_bytes(), b"xyz")
        after = worker.stat()
        self.assertEqual((after.st_size, after.st_mtime_ns), (before.st_size, before.st_mtime_ns))
        self.assertEqual((result["files"], result["bytes"]), (1, 3))
        self.assertEqual([skip["path"] for skip in result["skipped"]], [str(worker.parent)])
        self.assertFalse(primary.exists())

    @unittest.skipUnless(os.name == "nt", "Windows open-file deletion")
    def test_locked_file_allows_retirement_and_reports_partial_cleanup(self):
        job = self.fixture.dispatch("11")["11"]
        first = self.write(Path(job["scratch"]) / "a.bin")
        locked = self.write(Path(job["scratch"]) / "z.bin", b"locked")
        primary = self.write(self.primary_run() / "discard-on-retire" / "temporary.bin")
        self.ready_to_retire(job)
        with locked.open("rb") as handle:
            result = self.fixture.workflow("retire", "11")
            self.assertEqual(handle.read(), b"locked")
        self.assertEqual(result["retired"], job["branch"])
        cleanup = result["cleanup"]
        remaining = [path.read_bytes() for path in (first, locked) if path.exists()]
        self.assertEqual(cleanup["files"] + len(remaining), 3)
        self.assertEqual(cleanup["bytes"] + sum(map(len, remaining)), 12)
        self.assertEqual([skip["path"] for skip in cleanup["skipped"]], [str(locked.parent)])
        self.assertFalse(primary.exists())
        self.assertEqual(locked.read_bytes(), b"locked")
        if first.exists():
            self.assertEqual(first.read_bytes(), b"abc")
        self.assertNotIn("11", self.fixture.workflow("status")["jobs"])

    def test_cleanup_preserves_tracked_files_and_the_wrong_scratch_name(self):
        job = self.fixture.dispatch("11")["11"]
        worker = self.write(Path(job["runs"]) / "Discard-On-Retire" / "temporary.bin")
        tracked = self.write(self.primary_run() / "discard-on-retire" / "source.txt")
        self.fixture.git("add", "-f", str(tracked))
        self.fixture.git("commit", "-m", "Record a fixture source")
        self.ready_to_retire(job)
        result = self.fixture.workflow("retire", "11")["cleanup"]
        expected = {str(tracked.parent)}
        if os.name == "nt":
            expected.add(job["scratch"])
        self.assertEqual((result["files"], result["bytes"]), (0, 0))
        self.assertEqual({skip["path"] for skip in result["skipped"]}, expected)
        self.assertEqual(worker.read_bytes(), b"abc")
        self.assertEqual(tracked.read_bytes(), b"abc")
        self.assertEqual(self.fixture.git("status", "--porcelain"), "")

    def test_nested_repository_preserves_the_whole_scratch_root(self):
        job = self.fixture.dispatch("11")["11"]
        worker = self.write(Path(job["scratch"]) / "temporary.bin")
        nested = worker.parent / "nested"
        nested.mkdir()
        self.fixture.git("init", "-b", "main", checkout=nested)
        head = nested / ".git" / "HEAD"
        before = head.read_bytes()
        self.ready_to_retire(job)
        result = self.fixture.workflow("retire", "11")["cleanup"]
        self.assertEqual((result["files"], result["bytes"]), (0, 0))
        self.assertEqual([skip["path"] for skip in result["skipped"]], [str(worker.parent)])
        self.assertEqual(head.read_bytes(), before)
        self.assertEqual(worker.read_bytes(), b"abc")

    def test_worktree_ancestor_preserves_its_tracked_scratch_file(self):
        job = self.fixture.dispatch("11")["11"]
        worker = self.write(Path(job["scratch"]) / "temporary.bin")
        worktree = self.primary_run()
        worktree.parent.mkdir(parents=True)
        self.fixture.git("worktree", "add", "-b", "nested-work", worktree, "main")
        tracked = self.write(worktree / "discard-on-retire" / "tracked.txt")
        self.fixture.git("add", "discard-on-retire/tracked.txt", checkout=worktree)
        self.fixture.git("commit", "-m", "Record nested worktree evidence", checkout=worktree)
        self.ready_to_retire(job)

        result = self.fixture.workflow("retire", "11")["cleanup"]
        self.assertEqual(tracked.read_bytes(), b"abc")
        self.assertEqual(self.fixture.git("status", "--porcelain", checkout=worktree), "")
        self.assertEqual((result["files"], result["bytes"]), (1, 3))
        self.assertEqual([skip["path"] for skip in result["skipped"]], [str(tracked.parent)])
        self.assertFalse(worker.exists())

    def test_populated_bare_repository_preserves_the_whole_scratch_root(self):
        job = self.fixture.dispatch("11")["11"]
        worker = self.write(Path(job["scratch"]) / "temporary.bin")
        bare = worker.parent / "origin.git"
        self.fixture.git("init", "--bare", "-b", "main", bare)
        self.fixture.git("push", bare, "main")
        before = {path.relative_to(bare): path.read_bytes() for path in bare.rglob("*") if path.is_file()}
        primary = self.write(self.primary_run() / "discard-on-retire" / "temporary.bin")
        self.ready_to_retire(job)

        result = self.fixture.workflow("retire", "11")["cleanup"]
        self.assertEqual(before, {path.relative_to(bare): path.read_bytes() for path in bare.rglob("*")
                                  if path.is_file()})
        self.assertEqual(self.fixture.git("fsck", "--no-dangling", checkout=bare), "")
        self.assertEqual(worker.read_bytes(), b"abc")
        self.assertEqual((result["files"], result["bytes"]), (1, 3))
        self.assertEqual([skip["path"] for skip in result["skipped"]], [str(worker.parent)])
        self.assertFalse(primary.exists())
