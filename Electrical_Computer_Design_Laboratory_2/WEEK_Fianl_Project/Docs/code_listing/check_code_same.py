# Checks that the Korean-comment copies differ from the originals only in comments.
import re, sys, pathlib
root = pathlib.Path(sys.argv[1])
pairs = {
 "Final_Project": root / "Final_Project/Final_Project.srcs",
 "Test_Lamp_Button": root / "Final_Project_Test_Lamp_Button/Final_Project_Test_Lamp_Button.srcs",
}
def strip(text, ext):
    pat = r"//.*$" if ext == ".v" else r"#.*$"
    out = []
    for line in text.splitlines():
        line = re.sub(pat, "", line).rstrip()
        if line: out.append(line)
    return out
bad = 0
for sub, srcs in pairs.items():
    for f in sorted((root / "Docs/code_listing/src" / sub).iterdir()):
        orig = next(srcs.rglob(f.name))
        a = strip(orig.read_text(encoding="utf-8"), f.suffix)
        b = strip(f.read_text(encoding="utf-8"), f.suffix)
        ok = a == b
        bad += not ok
        print(("OK  " if ok else "DIFF"), sub, f.name)
        if not ok:
            for x, y in zip(a, b):
                if x != y: print("   ", repr(x), "\n   ", repr(y)); break
sys.exit(bad)
