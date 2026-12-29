#!/usr/bin/env python3
"""Unit and integration tests for factory CLI and skill script references."""

import os
import re
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FACTORY_BIN = ROOT / "scripts" / "factory"
SKILLS_DIR = ROOT / "skills"

REPO_REL_SCRIPT_RE = re.compile(
    r"(?<!\$\(factory path\)/)(?<!/)(?:skills/[A-Za-z0-9_./-]+/scripts/[A-Za-z0-9_._/-]+|\$(?:SK|SHIP)/scripts/[A-Za-z0-9_._/-]+)"
)
FACTORY_PATH_RE = re.compile(r"\$\(factory path\)/([A-Za-z0-9_./-]+)")
INLINE_FACTORY_CMD_RE = re.compile(r"`factory\s+([a-z][a-z0-9-]+)\b")
BLOCK_FACTORY_CMD_RE = re.compile(r"^\s*factory\s+([a-z][a-z0-9-]+)\b")
SCRIPT_TARGET_RE = re.compile(r'"\$FACTORY_ROOT/([^"$]+)"')


def supported_subcommands():
    res = subprocess.run(
        [str(FACTORY_BIN), "--list"],
        capture_output=True,
        text=True,
        check=True,
    )
    return {line.strip() for line in res.stdout.splitlines() if line.strip()}


def validate_skill_markdown(text, root, subcommands):
    errors = []
    in_fence = False
    for lineno, line in enumerate(text.splitlines(), start=1):
        stripped = line.strip()
        if stripped.startswith("```"):
            in_fence = not in_fence
            continue
        for m in REPO_REL_SCRIPT_RE.finditer(line):
            errors.append(f"line {lineno}: bare repo-relative script reference '{m.group(0)}'")
        for m in FACTORY_PATH_RE.finditer(line):
            rel = m.group(1)
            if not (root / rel).exists():
                errors.append(f"line {lineno}: missing $(factory path)/{rel}")
        cmd_matches = list(INLINE_FACTORY_CMD_RE.finditer(line))
        if in_fence:
            cmd_matches.extend(BLOCK_FACTORY_CMD_RE.finditer(line))
        for m in cmd_matches:
            sub = m.group(1)
            if sub not in subcommands:
                errors.append(f"line {lineno}: unknown factory subcommand '{sub}'")
    return errors


class SkillReferencesUnitTest(unittest.TestCase):
    def test_factory_targets_exist_on_disk(self):
        text = FACTORY_BIN.read_text(encoding="utf-8")
        targets = SCRIPT_TARGET_RE.findall(text)
        self.assertGreater(len(targets), 10)
        for rel in targets:
            self.assertTrue((ROOT / rel).is_file(), f"Missing target in scripts/factory: {rel}")

    def test_all_skill_docs_resolve_cleanly(self):
        subs = supported_subcommands()
        files = sorted(list(SKILLS_DIR.rglob("SKILL.md")) + list(SKILLS_DIR.rglob("references/*.md")))
        self.assertGreater(len(files), 10)
        all_errors = []
        for path in files:
            errs = validate_skill_markdown(path.read_text(encoding="utf-8"), ROOT, subs)
            for err in errs:
                all_errors.append(f"{path.relative_to(ROOT)}: {err}")
        self.assertEqual(all_errors, [], "\n".join(all_errors))

    def test_bogus_references_are_reported(self):
        subs = supported_subcommands()
        sample = "\n".join(
            [
                "Run `skills/00-fake/scripts/missing.sh --help`",
                "Run `factory does-not-exist --help`",
                "Read `$(factory path)/skills/00-fake/missing.txt`",
            ]
        )
        errs = validate_skill_markdown(sample, ROOT, subs)
        self.assertEqual(len(errs), 3, errs)
        self.assertIn("missing.sh", errs[0])
        self.assertIn("does-not-exist", errs[1])
        self.assertIn("missing", errs[2])


class SkillReferencesIntegrationTest(unittest.TestCase):
    def test_sync_and_factory_from_target_repo(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            fake_home = tmp_path / "home"
            target_repo = tmp_path / "target-project"
            fake_home.mkdir()
            target_repo.mkdir()
            subprocess.run(["git", "init", "-q", str(target_repo)], check=True)

            env = os.environ.copy()
            env["HOME"] = str(fake_home)
            env.pop("FACTORY_BIN_DIR", None)
            env["PATH"] = f"{fake_home / '.local' / 'bin'}:{env['PATH']}"

            sync_res = subprocess.run(
                [str(ROOT / "sync_skills.sh")],
                cwd=str(ROOT),
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(sync_res.returncode, 0, sync_res.stdout + sync_res.stderr)

            chk_res = subprocess.run(
                [str(ROOT / "sync_skills.sh"), "--check"],
                cwd=str(ROOT),
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(chk_res.returncode, 0, chk_res.stdout + chk_res.stderr)

            agent_roots = [
                fake_home / ".gemini" / "config" / "skills",
                fake_home / ".gemini" / "skills",
                fake_home / ".claude" / "skills",
                fake_home / ".cursor" / "skills",
                fake_home / ".config" / "opencode" / "skills",
            ]
            for root_dir in agent_roots:
                self.assertTrue((root_dir / "clean-wt" / "SKILL.md").is_file(), str(root_dir))
                self.assertTrue((root_dir / "issue-shipping" / "SKILL.md").is_file(), str(root_dir))

            help_subcmds = [
                "clean-wt",
                "wt-up",
                "wt-down",
                "wt-state",
                "wt-test",
                "wt-e2e",
                "wt-preflight",
                "post-report",
                "ship-pr",
                "review",
                "e2e-worktree",
                "build-pdf",
                "fetch-todo",
            ]
            for sub in help_subcmds:
                res = subprocess.run(
                    ["factory", sub, "--help"],
                    cwd=str(target_repo),
                    env=env,
                    capture_output=True,
                    text=True,
                    check=False,
                )
                self.assertEqual(res.returncode, 0, f"factory {sub} --help failed: {res.stderr}")

            path_res = subprocess.run(
                ["factory", "path", "skills/03-verify/issue-testing/scripts/ui_checks.template.mjs"],
                cwd=str(target_repo),
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(path_res.returncode, 0, path_res.stderr)
            self.assertTrue(Path(path_res.stdout.strip()).is_file())


if __name__ == "__main__":
    unittest.main(verbosity=2)
