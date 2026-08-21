#!/usr/bin/env python3
# RMIT University Vietnam
# Course: COSC2767|COSC2805 Systems Deployment and Operations
# Semester: 2026B
# Assessment: Assignment 2
# Author: YOUR TEAM
# ID: YOUR STUDENT IDS
# Created date: 21/08/2026
# Last modified: 21/08/2026
# Acknowledgement: Official Jenkins (https://www.jenkins.io/doc/book/pipeline/syntax/), Playwright (https://playwright.dev/docs/ci), Docker (https://docs.docker.com/), and AWS (https://docs.aws.amazon.com/AmazonECR/latest/userguide/registry_auth.html) documentation; AI-assisted drafting with OpenAI Codex.

"""Run a Django test command and expose its result as dependency-free JUnit XML."""

import argparse
import subprocess
import sys
import time
import xml.etree.ElementTree as ET
from pathlib import Path


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--suite", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    command = args.command[1:] if args.command[:1] == ["--"] else args.command
    if not command:
        parser.error("a command is required after --")

    started = time.monotonic()
    completed = subprocess.run(
        [sys.executable, *command] if command[0].endswith(".py") else command,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        check=False,
    )
    duration = time.monotonic() - started
    sys.stdout.write(completed.stdout)

    suite = ET.Element(
        "testsuite",
        name=args.suite,
        tests="1",
        failures="1" if completed.returncode else "0",
        errors="0",
        time=f"{duration:.3f}",
    )
    case = ET.SubElement(suite, "testcase", name="django-test-command", classname=args.suite, time=f"{duration:.3f}")
    if completed.returncode:
        failure = ET.SubElement(case, "failure", message=f"Django tests exited with status {completed.returncode}")
        failure.text = completed.stdout
    output = ET.SubElement(case, "system-out")
    output.text = completed.stdout

    output_path = Path(args.output)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    ET.ElementTree(suite).write(output_path, encoding="utf-8", xml_declaration=True)
    return completed.returncode


if __name__ == "__main__":
    raise SystemExit(main())
