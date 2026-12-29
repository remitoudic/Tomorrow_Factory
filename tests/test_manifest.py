#!/usr/bin/env python3
"""Bidirectional validation of skills on disk, .sync-aliases, and factory.manifest.yaml."""

import re
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def parse_manifest(manifest_path: Path):
    """Parse stages/skills, aliases, roadmap_gaps, and path entries from factory.manifest.yaml."""
    lines = manifest_path.read_text(encoding="utf-8").splitlines()
    section = None
    skills = {}
    aliases = {}
    all_paths = []

    current_skill_name = None
    for raw in lines:
        stripped = raw.strip()
        if not stripped or stripped.startswith("#"):
            continue
        indent = len(raw) - len(raw.lstrip(" "))

        if indent == 0:
            current_skill_name = None
            if stripped.startswith("stages:"):
                section = "stages"
            elif stripped.startswith("aliases:"):
                section = "aliases"
            elif stripped.startswith("roadmap_gaps:"):
                section = "roadmap_gaps"
            else:
                section = None
            continue

        m_path = re.match(r"^\s*path:\s*(.+)$", raw)
        if m_path:
            all_paths.append(m_path.group(1).strip())

        if section == "stages":
            m_name = re.match(r"^\s*-\s*name:\s*(.+)$", raw)
            if m_name:
                current_skill_name = m_name.group(1).strip()
                skills[current_skill_name] = ""
            elif current_skill_name and m_path:
                skills[current_skill_name] = m_path.group(1).strip()
                current_skill_name = None
        elif section == "aliases" and indent == 2 and ":" in stripped:
            k, v = stripped.split(":", 1)
            aliases[k.strip()] = v.strip()

    return skills, aliases, all_paths


def parse_sync_aliases(aliases_path: Path):
    aliases = {}
    if not aliases_path.is_file():
        return aliases
    for raw in aliases_path.read_text(encoding="utf-8").splitlines():
        clean = raw.split("#", 1)[0].strip()
        if not clean or "=" not in clean:
            continue
        k, v = clean.split("=", 1)
        aliases[k.strip()] = v.strip()
    return aliases


def discover_disk_skills(skills_root: Path):
    found = {}
    if not skills_root.is_dir():
        return found
    for stage_dir in sorted(skills_root.iterdir()):
        if not stage_dir.is_dir() or stage_dir.name.startswith("."):
            continue
        for skill_dir in sorted(stage_dir.iterdir()):
            if not skill_dir.is_dir() or skill_dir.name.startswith("."):
                continue
            if (skill_dir / "SKILL.md").is_file():
                found[skill_dir.name] = f"skills/{stage_dir.name}/{skill_dir.name}"
    return found


def validate_repo(repo_root: Path):
    errors = []
    manifest_skills, manifest_aliases, manifest_paths = parse_manifest(repo_root / "factory.manifest.yaml")
    disk_skills = discover_disk_skills(repo_root / "skills")
    sync_aliases = parse_sync_aliases(repo_root / ".sync-aliases")

    for name in sorted(set(disk_skills) - set(manifest_skills)):
        errors.append(f"Skill on disk missing from factory.manifest.yaml: {name} ({disk_skills[name]})")
    for name in sorted(set(manifest_skills) - set(disk_skills)):
        errors.append(f"Skill in factory.manifest.yaml missing on disk: {name} ({manifest_skills[name]})")
    for name in sorted(set(disk_skills) & set(manifest_skills)):
        if manifest_skills[name] != disk_skills[name]:
            errors.append(
                f"Skill path mismatch for {name}: manifest='{manifest_skills[name]}' vs disk='{disk_skills[name]}'"
            )

    for rel in manifest_paths:
        if not (repo_root / rel).exists():
            errors.append(f"Manifest path missing on disk: {rel}")

    for alias in sorted(set(sync_aliases) - set(manifest_aliases)):
        errors.append(f"Alias in .sync-aliases missing from factory.manifest.yaml: {alias}")
    for alias in sorted(set(manifest_aliases) - set(sync_aliases)):
        errors.append(f"Alias in factory.manifest.yaml missing from .sync-aliases: {alias}")
    for alias in sorted(set(sync_aliases) & set(manifest_aliases)):
        if sync_aliases[alias] != manifest_aliases[alias]:
            errors.append(
                f"Alias target mismatch for {alias}: .sync-aliases='{sync_aliases[alias]}' vs manifest='{manifest_aliases[alias]}'"
            )
        if sync_aliases[alias] not in disk_skills:
            errors.append(f"Alias {alias} points to unknown skill: {sync_aliases[alias]}")

    return errors


class ManifestConsistencyTest(unittest.TestCase):
    def test_repo_manifest_and_aliases_match_disk(self):
        errors = validate_repo(ROOT)
        self.assertEqual(errors, [], "\n".join(errors))

    def test_detects_missing_skill_and_alias_drift_in_both_directions(self):
        with tempfile.TemporaryDirectory() as tmp:
            troot = Path(tmp)
            (troot / "skills" / "01-intake" / "alpha").mkdir(parents=True)
            (troot / "skills" / "01-intake" / "alpha" / "SKILL.md").write_text("---\nname: alpha\n---\n")
            (troot / "skills" / "01-intake" / "unlisted-skill").mkdir(parents=True)
            (troot / "skills" / "01-intake" / "unlisted-skill" / "SKILL.md").write_text("---\nname: unlisted-skill\n---\n")

            (troot / ".sync-aliases").write_text("a=alpha\nextra-alias=alpha\n", encoding="utf-8")
            (troot / "factory.manifest.yaml").write_text(
                "\n".join(
                    [
                        "name: test",
                        "stages:",
                        "  - id: 01-intake",
                        "    path: skills/01-intake",
                        "    skills:",
                        "      - name: alpha",
                        "        path: skills/01-intake/alpha",
                        "      - name: ghost-skill",
                        "        path: skills/01-intake/ghost-skill",
                        "aliases:",
                        "  a: alpha",
                        "  missing-in-sync: alpha",
                    ]
                ),
                encoding="utf-8",
            )

            errors = validate_repo(troot)
            joined = "\n".join(errors)
            self.assertIn("unlisted-skill", joined)
            self.assertIn("ghost-skill", joined)
            self.assertIn("extra-alias", joined)
            self.assertIn("missing-in-sync", joined)


if __name__ == "__main__":
    unittest.main(verbosity=2)
