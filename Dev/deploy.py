"""Mirror PlateCanvas from the dev copy (D:) to the live WoW folder (E:).

Run from anywhere: python -I Dev/deploy.py [--dry-run]

Copies everything except Dev/, deletes everything else in the live folder, and refuses
to run when a TOC entry is missing or does not compile, or when the paths look swapped.
"""
import filecmp
import glob
import os
import shutil
import subprocess
import sys

SOURCE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TARGET = r"E:\World of Warcraft\_forever_\Interface\AddOns\PlateCanvas"
LUA = r"C:\Program Files (x86)\Lua\5.1\lua.exe"
SKIP = {"Dev"}


def fail(message):
    print("deploy aborted: " + message)
    sys.exit(1)


def shipped():
    files = set()
    for base, dirs, names in os.walk(SOURCE):
        if base == SOURCE:
            dirs[:] = [d for d in dirs if d not in SKIP and not d.startswith(".")]
        for name in names:
            files.add(os.path.relpath(os.path.join(base, name), SOURCE).replace("\\", "/"))
    return files


def toc_entries(files):
    entries = set()
    for toc in glob.glob(os.path.join(SOURCE, "*.toc")):
        with open(toc, encoding="utf-8-sig") as handle:
            for line in handle:
                line = line.strip().replace("\\", "/")
                if not line or line.startswith("#"):
                    continue
                if line not in files:
                    fail("TOC entry not shipped (%s): %s" % (os.path.basename(toc), line))
                entries.add(line)
    return entries


def check_compile(entries):
    lua_files = sorted(e for e in entries if e.endswith(".lua"))
    script = "for _, f in ipairs(arg) do local ok, err = loadfile(f) if not ok then print(err) os.exit(1) end end"
    # "-" reads the script from stdin and puts the remaining arguments into arg
    result = subprocess.run([LUA, "-"] + lua_files, input=script, cwd=SOURCE, capture_output=True, text=True)
    if result.returncode != 0:
        print(result.stdout + result.stderr)
        fail("Lua file does not compile")
    print("compile: %d files ok" % len(lua_files))


def check_paths():
    source, target = os.path.normcase(SOURCE), os.path.normcase(TARGET)
    for marker in ("Dev/deploy.py", "PlateCanvas.toc"):
        if not os.path.exists(os.path.join(SOURCE, marker)):
            fail("source is not the dev copy (no %s): %s" % (marker, SOURCE))
    if source == target or not target.endswith(os.path.normcase(r"\Interface\AddOns\PlateCanvas")):
        fail("target is not the live AddOns folder: " + TARGET)
    if not os.path.isdir(TARGET):
        fail("target folder does not exist: " + TARGET)
    if os.path.exists(os.path.join(TARGET, "Dev")):
        fail("target holds Dev/; is it a dev copy?")


def main():
    dry = "--dry-run" in sys.argv
    check_paths()
    files = shipped()
    check_compile(toc_entries(files))
    copied, updated, deleted = [], [], []
    for rel in sorted(files):
        src, dst = os.path.join(SOURCE, rel), os.path.join(TARGET, rel)
        if os.path.isfile(dst) and filecmp.cmp(src, dst, shallow=False):
            continue
        (updated if os.path.exists(dst) else copied).append(rel)
        if not dry:
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            shutil.copy2(src, dst)
    for base, dirs, names in os.walk(TARGET, topdown=False):
        for name in names:
            rel = os.path.relpath(os.path.join(base, name), TARGET).replace("\\", "/")
            if rel not in files:
                deleted.append(rel)
                if not dry:
                    path = os.path.join(base, name)
                    os.chmod(path, 0o666)
                    os.remove(path)
        if not dry and base != TARGET and not os.listdir(base):
            try:
                os.rmdir(base)
            except OSError:
                print("  note: empty folder in use, left in place: " + base)
    for label, items in (("copied", copied), ("updated", updated), ("deleted", deleted)):
        for rel in items[:40]:
            print("  %s %s" % (label, rel))
        if len(items) > 40:
            print("  ... %d more %s" % (len(items) - 40, label))
    print("%scopied %d / updated %d / deleted %d" % ("[dry run] " if dry else "", len(copied), len(updated), len(deleted)))


if __name__ == "__main__":
    main()
