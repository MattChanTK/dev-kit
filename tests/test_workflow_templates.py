#!/usr/bin/env python3
"""dev-kit only (outside kit/, so never copied into projects): the workflow templates a project is set up from
(templates/*/.github/workflows/) run every Mac step through kit/tools/lane.sh. A project's own workflows are
checked by kit/tools/lint_repo.py workflows, which kit/tools/check.sh runs in every repo. Run by .github/workflows/test.yml."""
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "kit", "tools"))
import lint_repo as lo  # noqa: E402

lo.ROOT = ROOT
templates = [p for p in lo.find_workflow_files() if "/templates/" in p.replace(os.sep, "/")]
findings = lo.lint_workflows(templates)
if not templates:
    print("FAIL no workflow templates found under templates/*/.github/workflows")
    raise SystemExit(1)
for f in findings:
    print(f)
print(f"{'PASS' if not findings else 'FAIL'} {len(templates)} workflow templates run every Mac step in a lane")
raise SystemExit(1 if findings else 0)
