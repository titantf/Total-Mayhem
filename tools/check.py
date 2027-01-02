#!/usr/bin/env python3
"""Checks that the README lists every setting and command as the code has it, and that every text is there and used."""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent


def main():
    source = "\n".join(p.read_text(encoding="utf-8") for p in sorted((ROOT / "scripting").glob("**/*")) if p.suffix in (".sp", ".inc"))
    readme = (ROOT / "README.md").read_text(encoding="utf-8")
    problems = []

    settings = dict(re.findall(r'CreateConVar\("(\w+)", "([^"]*)"', source))
    listed = dict(re.findall(r"^\| `(\w+)` \| `([^`]*)` \|", readme, re.M))
    for name in sorted(settings.keys() | listed.keys()):
        if settings.get(name) != listed.get(name):
            problems.append(f"setting {name}: {settings.get(name)} in the code, {listed.get(name)} in the README")

    commands = set(re.findall(r'Reg(?:Admin|Console|Server)Cmd\("(\w+)"', source))
    problems += [f"command {name} is not in the README" for name in sorted(commands) if f"`{name}" not in readme]

    phrases = {}
    for path in sorted((ROOT / "translations").glob("*.phrases.txt")):
        text = path.read_text(encoding="utf-8")
        if text.count("{") != text.count("}") or text.count('"') % 2:
            problems.append(f"{path.name}: a bracket or quote is missing")
        for name, block in re.findall(r'^\t"([^"]+)"\n\t\{\n(.*?)^\t\}', text, re.M | re.S):
            phrases[name] = block
    used = {name for pair in re.findall(r'%[tT]", (?:[^;"]*\? )?"([A-Z][^"]*)"(?: : "([A-Z][^"]*)")?', source) for name in pair if name}
    problems += [f"no text for {name!r}" for name in sorted(used - phrases.keys())]
    problems += [f"text {name!r} is never used" for name in sorted(phrases.keys() - used)]
    for name, block in phrases.items():
        count = len(re.findall(r"\{\d+:", block))
        english = re.search(r'"en"\s+"([^"]*)"', block)
        if not english or {int(i) for i in re.findall(r"\{(\d+)\}", english.group(1))} != set(range(1, count + 1)):
            problems.append(f"text {name!r} has no English or does not use its values")

    for problem in problems:
        print(f"::error::{problem}")
    print(f"{len(settings)} settings, {len(commands)} commands, {len(phrases)} texts, {len(problems)} problems")
    return bool(problems)


if __name__ == "__main__":
    sys.exit(main())
