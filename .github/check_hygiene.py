#!/usr/bin/env python3
"""Keep local paths and assistant-session traces out of what this repository shares.

The same file sits at .github/check_hygiene.py in all seven repositories of the
family (scopusflow, scopusflow-py, depictr, depictr-py, theoryforge, pilotr,
lexsync), so change every copy together. It needs only the standard library and
git.

The repositories are public, and some of their commits are prepared with an AI
coding assistant. The maintainer is the author and committer of every commit,
and the assistant is credited only through a Co-Authored-By trailer. The check
looks for three things that must not reach a shared branch:

1. Session traces in the commit messages under review: a link to an assistant
   session on claude.ai, a Claude-Session trailer, or a 'Generated with' footer
   naming Claude Code.
2. A commit under review whose author or committer is the assistant: the name
   Claude, or an address at anthropic.com.
3. In tracked text files (and untracked ones that git does not ignore), the same
   session traces, or a local path that names a user account: C:\\Users\\<name>,
   /c/Users/<name>, /Users/<name> or /home/<name>, the assistant's temporary or
   project folders, or the file field that reference managers such as Zotero
   write into a .bib export. Placeholder names (user, username, you, runner,
   <name>, $USER and the like) are allowed, and a line that has to keep such a
   path can carry the marker 'hygiene: allow'.

With --parse it also parses the R and Python files that differ from the base,
and skips R when Rscript is not installed.

The commits under review are those after --base and up to --head (default
HEAD). CI passes the pull request's base or the commit before a push. Without
--base, they are the commits that no remote branch holds yet, which is what a
session wants to know before it pushes. History before the base is never
checked, since published commits are not rewritten.

Exit status: 0 when nothing is found, 1 when something is, 2 when the check
cannot run.
"""

import argparse
import re
import shutil
import subprocess
import sys
from pathlib import Path

# Session traces. Each pattern is written so that this file does not match it.
SESSION = re.compile(
    r"claude\.ai/code/session"
    r"|^[ \t>]*Claude-Session[ \t]*:"
    r"|Generated with \[?Claude[ \t]Code",
    re.IGNORECASE | re.MULTILINE,
)
SEP = r"(?:\\\\|\\|/)+"
NAME = r"([^\\/\s\"'`<>|:;,)(\]\[{}]+|<[^>]*>)"
LOCAL_PATH = re.compile(
    r"(?<![A-Za-z])[A-Za-z]\\?:" + SEP + r"Users" + SEP + NAME
    + r"|(?<![\w.~])/[a-z]/Users/" + NAME
    + r"|(?<![\w.~:/])/Users/" + NAME
    + r"|(?<![\w.~:/])/home/" + NAME,
    re.IGNORECASE,
)
ASSISTANT_DIRS = re.compile(
    r"AppData" + SEP + r"Local" + SEP + r"Temp" + SEP + r"claude\b"
    r"|\.claude" + SEP + r"projects" + SEP,
    re.IGNORECASE,
)
BIB_FILE_FIELD = re.compile(r"^\s*file\s*=\s*[{\"]", re.IGNORECASE | re.MULTILINE)
PLACEHOLDER_NAMES = {
    "user", "username", "user-name", "user_name", "users", "you", "yourname",
    "your-name", "your_name", "yourusername", "me", "name", "runner", "example",
    "someone", "jdoe", "janedoe", "johndoe", "foo", "bar", "public", "default",
    "shared", "all users", "...", "\u2026", "x", "xxx",
}
ALLOW_MARK = "hygiene: allow"
MAX_BYTES = 5_000_000
ASSISTANT_NAME = re.compile(r"^claude(?:\[bot\])?$", re.IGNORECASE)


def git(*args, check=True):
    """Run git and return its standard output as text."""
    result = subprocess.run(
        ["git", *args], capture_output=True, text=True, encoding="utf-8", errors="replace"
    )
    if check and result.returncode != 0:
        raise RuntimeError(f"git {' '.join(args)} failed: {result.stderr.strip()}")
    return result.stdout


def is_placeholder(name):
    name = name.strip().strip("'\"")
    return not name or name[0] in "<$%{[*" or name.lower() in PLACEHOLDER_NAMES


def commit_exists(ref):
    return bool(ref) and set(ref) != {"0"} and git(
        "rev-parse", "--verify", "--quiet", f"{ref}^{{commit}}", check=False
    ).strip() != ""


def commits_under_review(base, head):
    """Return (description, rev-list arguments) for the commits to check."""
    if base and commit_exists(base):
        return f"{base[:12]}..{head}", [f"{base}..{head}"]
    if base and set(base) != {"0"}:
        print(f"note: base {base[:12]} is not in this clone; checking {head} alone")
        return head, ["-1", head]
    return "commits not yet on any remote", [head, "--not", "--remotes"]


def check_commits(rev_args):
    problems = []
    log = git("log", "--format=%H%x00%an%x00%ae%x00%cn%x00%ce%x00%B%x1e", *rev_args)
    count = 0
    for record in log.split("\x1e"):
        record = record.strip("\n")
        if not record:
            continue
        count += 1
        sha, an, ae, cn, ce, body = record.split("\x00", 5)
        short = sha[:12]
        for role, name, email in (("author", an, ae), ("committer", cn, ce)):
            if ASSISTANT_NAME.match(name.strip()) or email.lower().endswith("@anthropic.com"):
                problems.append(
                    f"commit {short}: the {role} is '{name}'. The maintainer must be author "
                    "and committer; credit the assistant with a Co-Authored-By trailer only"
                )
        for match in SESSION.finditer(body):
            trace = match.group(0).strip()
            problems.append(f"commit {short}: the message carries a session trace ('{trace}')")
    return count, problems


def files_to_scan(root):
    listed = git("ls-files", "-z", "--cached", "--others", "--exclude-standard")
    own = Path(__file__).resolve()
    for rel in sorted(set(filter(None, listed.split("\0")))):
        path = root / rel
        try:
            if path.resolve() == own or not path.is_file() or path.stat().st_size > MAX_BYTES:
                continue
        except OSError:
            continue
        yield rel, path


def check_files(root):
    problems = []
    scanned = 0
    for rel, path in files_to_scan(root):
        data = path.read_bytes()
        if b"\0" in data[:8192]:
            continue
        scanned += 1
        text = data.decode("utf-8", errors="replace")
        is_bib = rel.lower().endswith(".bib")
        for number, line in enumerate(text.splitlines(), 1):
            if ALLOW_MARK in line:
                continue
            found = []
            match = SESSION.search(line)
            if match:
                found.append(f"a session trace ('{match.group(0).strip()}')")
            for match in LOCAL_PATH.finditer(line):
                name = next(g for g in match.groups() if g is not None)
                if not is_placeholder(name):
                    found.append(f"a local path naming an account ('{match.group(0)}')")
                    break
            if ASSISTANT_DIRS.search(line):
                found.append("a path into the assistant's local folders")
            if is_bib and BIB_FILE_FIELD.match(line):
                found.append("a reference manager's file field, which holds a local path")
            for item in found:
                problems.append(f"{rel}:{number}: {item}")
    return scanned, problems


def changed_files(base):
    """Files that differ from the base in the working tree, plus untracked ones."""
    ref = base if base and commit_exists(base) else "HEAD"
    names = git("diff", "--name-only", "--diff-filter=ACMR", "-z", ref).split("\0")
    names += git("ls-files", "-z", "--others", "--exclude-standard").split("\0")
    return sorted(set(filter(None, names)))


def check_parse(root, names):
    problems = []
    py = [n for n in names if n.endswith(".py") and (root / n).is_file()]
    for name in py:
        try:
            compile((root / name).read_bytes(), name, "exec", dont_inherit=True)
        except SyntaxError as error:
            problems.append(f"{name}:{error.lineno}: does not parse: {error.msg}")
    r_files = [n for n in names if n.lower().endswith(".r") and (root / n).is_file()]
    rscript = shutil.which("Rscript")
    if r_files and not rscript:
        print(f"note: Rscript is not installed, so {len(r_files)} R file(s) were not parsed")
    elif r_files:
        code = (
            "bad <- FALSE; for (f in commandArgs(TRUE)) "
            "tryCatch(parse(f, keep.source = FALSE), error = function(e) { "
            "cat(f, ': does not parse: ', gsub('[[:space:]]+', ' ', conditionMessage(e)), "
            "'\\n', sep = ''); "
            "bad <<- TRUE }); quit(status = bad)"
        )
        result = subprocess.run(
            [rscript, "--vanilla", "-e", code, *r_files], cwd=root,
            capture_output=True, text=True, encoding="utf-8", errors="replace",
        )
        if result.returncode != 0:
            problems += [line for line in result.stdout.splitlines() if line.strip()] or [
                f"Rscript failed: {result.stderr.strip()[:300]}"
            ]
    return len(py) + len(r_files), problems


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--base", default="", help="last commit already shared")
    parser.add_argument("--head", default="HEAD", help="last commit to check (default HEAD)")
    parser.add_argument(
        "--parse", action="store_true", help="also parse changed R and Python files"
    )
    args = parser.parse_args(argv)
    try:
        root = Path(git("rev-parse", "--show-toplevel").strip())
        description, rev_args = commits_under_review(args.base.strip(), args.head)
        n_commits, problems = check_commits(rev_args)
        n_files, file_problems = check_files(root)
        problems += file_problems
        if args.parse:
            n_parsed, parse_problems = check_parse(root, changed_files(args.base.strip()))
            problems += parse_problems
    except RuntimeError as error:
        print(f"check_hygiene: {error}", file=sys.stderr)
        return 2
    summary = f"{n_commits} commit(s) ({description}) and {n_files} text file(s) checked"
    if args.parse:
        summary += f"; {n_parsed} changed R or Python file(s) parsed"
    if problems:
        print("\n".join(problems))
        print(f"\n{len(problems)} problem(s) found; {summary}.")
        print(
            "Fix files before committing them. A commit that is not yet on a shared branch "
            "can be reworded or re-authored; a published one is left as it is."
        )
        return 1
    print(f"Nothing to fix: {summary}.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
