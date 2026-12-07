"""Comment stripping for the Final_Project commentary (해설서).

strip_lines(path) -> list of (original_line_no, code_text) with comments removed.
Lines that are only a comment are dropped; blank lines are kept (collapsed later).
"""
import re
import sys


def _strip_verilog_line(line, in_block):
    out = []
    i = 0
    in_str = False
    while i < len(line):
        c = line[i]
        if in_block:
            if line.startswith("*/", i):
                in_block = False
                i += 2
            else:
                i += 1
            continue
        if in_str:
            out.append(c)
            if c == "\\" and i + 1 < len(line):
                out.append(line[i + 1])
                i += 2
                continue
            if c == '"':
                in_str = False
            i += 1
            continue
        if c == '"':
            in_str = True
            out.append(c)
            i += 1
            continue
        if line.startswith("//", i):
            break
        if line.startswith("/*", i):
            in_block = True
            i += 2
            continue
        out.append(c)
        i += 1
    return "".join(out).rstrip(), in_block


def _strip_xdc_line(line):
    # '#' starts a comment unless it is inside {...} or "..." (not used in these files)
    idx = line.find("#")
    return (line if idx < 0 else line[:idx]).rstrip()


def strip_lines(path):
    with open(path, encoding="utf-8") as f:
        raw = f.read().splitlines()
    res = []
    in_block = False
    is_xdc = path.lower().endswith(".xdc")
    for n, line in enumerate(raw, 1):
        if is_xdc:
            code = _strip_xdc_line(line)
            had_comment = "#" in line
        else:
            code, in_block_new = _strip_verilog_line(line, in_block)
            had_comment = ("//" in line) or ("/*" in line) or in_block or in_block_new
            in_block = in_block_new
        if code.strip() == "":
            if had_comment:
                continue          # comment-only line: drop
            res.append((n, ""))   # real blank line
        else:
            res.append((n, code))
    return res


if __name__ == "__main__":
    for p in sys.argv[1:]:
        print("=" * 20, p)
        prev_blank = True
        for n, code in strip_lines(p):
            if code == "":
                if prev_blank:
                    continue
                prev_blank = True
            else:
                prev_blank = False
            print(f"{n:4d}| {code}")
