"""Builds Final_Project_해설서.pdf (source code commentary).

    python Docs/build_manual.py

Left column : source code with comments removed (line numbers = original file)
Right column: commentary (content.py)

The HTML is printed to PDF with headless Chrome / Edge.
Chunks in content.py are given by ORIGINAL line ranges; the script checks
that every code line of every file belongs to exactly one chunk, so after a
source change it stops and names the lines that are no longer covered.
"""
import html
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)                       # WEEK_Fianl_Project
sys.path.insert(0, HERE)

from strip import strip_lines                      # noqa: E402
import content                                     # noqa: E402

OUT_HTML = os.path.join(HERE, "manual.html")
OUT_PDF = os.path.join(HERE, "Final_Project_해설서.pdf")

BROWSERS = [
    r"C:\Program Files\Google\Chrome\Application\chrome.exe",
    r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
]

# ---------------------------------------------------------------------------
# syntax highlighting
# ---------------------------------------------------------------------------
V_KEYWORDS = set("""module endmodule input output inout reg wire integer real parameter
localparam always initial begin end if else case endcase default function endfunction
task endtask assign for posedge negedge or""".split())

V_TOKEN = re.compile(r"""
    (?P<str>"[^"]*")
  | (?P<sys>\$\w+)
  | (?P<dir>`\w+)
  | (?P<num>\d*'[sS]?[bodhBODH][0-9a-fA-F_xzXZ]+|\b\d[\d_]*(?:\.\d+)?\b)
  | (?P<id>[A-Za-z_]\w*)
  | (?P<other>.)
""", re.X)

X_KEYWORDS = set("set_property create_clock get_ports".split())
X_PROPS = set("PACKAGE_PIN IOSTANDARD".split())


def hl_verilog(text):
    out = []
    for m in V_TOKEN.finditer(text):
        kind = m.lastgroup
        tok = html.escape(m.group())
        if kind == "str":
            out.append(f'<span class="s">{tok}</span>')
        elif kind in ("sys", "dir"):
            out.append(f'<span class="d">{tok}</span>')
        elif kind == "num":
            out.append(f'<span class="n">{tok}</span>')
        elif kind == "id" and m.group() in V_KEYWORDS:
            out.append(f'<span class="k">{tok}</span>')
        else:
            out.append(tok)
    return "".join(out)


def hl_xdc(text):
    out = []
    for m in re.finditer(r"[A-Za-z_][\w\-]*|\d+(?:\.\d+)?|.", text):
        tok = html.escape(m.group())
        if m.group() in X_KEYWORDS:
            out.append(f'<span class="k">{tok}</span>')
        elif m.group() in X_PROPS or m.group().startswith("LVCMOS"):
            out.append(f'<span class="d">{tok}</span>')
        elif re.fullmatch(r"\d+(?:\.\d+)?", m.group()):
            out.append(f'<span class="n">{tok}</span>')
        else:
            out.append(tok)
    return "".join(out)


# ---------------------------------------------------------------------------
# commentary mini markup
# ---------------------------------------------------------------------------
TAGS = {
    "용도": "t-use", "동작": "t-how", "이유": "t-why", "참고": "t-note",
    "값": "t-val", "사용처": "t-val", "주의": "t-warn", "예": "t-note",
}
TAG_LABEL = {"이유": "필요한 이유"}


def inline(s):
    s = html.escape(s, quote=False)
    s = re.sub(r"`([^`]+)`", r"<code>\1</code>", s)
    s = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", s)
    return s


def markup(src):
    lines = src.strip("\n").split("\n")
    # remove common indentation
    ind = min((len(l) - len(l.lstrip()) for l in lines if l.strip()), default=0)
    lines = [l[ind:] for l in lines]
    out = []
    para = []
    lists = []          # stack of (tag, indent)
    table = []
    i = 0

    def flush_para():
        if para:
            out.append("<p>" + inline(" ".join(para)) + "</p>")
            para.clear()

    def close_lists(to_indent=-1):
        while lists and lists[-1][1] > to_indent:
            out.append(f"</li></{lists[-1][0]}>")
            lists.pop()

    def flush_table():
        if not table:
            return
        rows = [r for r in table if not re.fullmatch(r"\|[\s\-:|]+\|", r)]
        h = ["<table class='mt'>"]
        for k, r in enumerate(rows):
            cells = [c.strip() for c in r.strip().strip("|").split("|")]
            tag = "th" if k == 0 else "td"
            h.append("<tr>" + "".join(f"<{tag}>{inline(c)}</{tag}>" for c in cells) + "</tr>")
        h.append("</table>")
        out.append("".join(h))
        table.clear()

    while i < len(lines):
        line = lines[i]
        s = line.strip()
        if s.startswith("```"):
            flush_para(); close_lists(); flush_table()
            j = i + 1
            block = []
            while j < len(lines) and not lines[j].strip().startswith("```"):
                block.append(lines[j])
                j += 1
            out.append("<pre class='mini'>" + html.escape("\n".join(block)) + "</pre>")
            i = j + 1
            continue
        if s.startswith("|"):
            flush_para(); close_lists()
            table.append(s)
            i += 1
            continue
        flush_table()
        if not s:
            flush_para(); close_lists()
            i += 1
            continue
        m_tag = re.match(r"@(\S+)\s*(.*)", s)
        m_li = re.match(r"(\s*)(- |\d+\. )(.*)", line)
        if s.startswith("## "):
            flush_para(); close_lists()
            out.append(f"<h3>{inline(s[3:])}</h3>")
        elif s.startswith("### "):
            flush_para(); close_lists()
            out.append(f"<h5>{inline(s[4:])}</h5>")
        elif m_tag and m_tag.group(1) in TAGS:
            flush_para(); close_lists()
            name = m_tag.group(1)
            label = TAG_LABEL.get(name, name)
            out.append(f"<p class='tg'><span class='tag {TAGS[name]}'>{label}</span> "
                       f"{inline(m_tag.group(2))}</p>")
        elif m_li:
            flush_para()
            indent = len(m_li.group(1))
            kind = "ol" if m_li.group(2)[0].isdigit() else "ul"
            if lists and lists[-1][1] == indent:
                out.append("</li><li>")
            elif lists and lists[-1][1] > indent:
                close_lists(indent)
                if lists:
                    out.append("</li><li>")
                else:
                    out.append(f"<{kind}><li>"); lists.append((kind, indent))
            else:
                out.append(f"<{kind}><li>"); lists.append((kind, indent))
            out.append(inline(m_li.group(3)))
        elif lists and line.startswith(" "):
            out.append(" " + inline(s))          # continuation of a list item
        else:
            close_lists()
            para.append(s)
        i += 1
    flush_para(); close_lists(); flush_table()
    return "\n".join(out)


# ---------------------------------------------------------------------------
# code chunks
# ---------------------------------------------------------------------------
def code_block(lines, is_xdc):
    """lines: list of (line_no, text) -> html of the code panel."""
    # collapse blank runs, trim blank ends
    res = []
    for n, t in lines:
        if t == "" and (not res or res[-1][1] == ""):
            continue
        res.append((n, t))
    while res and res[-1][1] == "":
        res.pop()
    hl = hl_xdc if is_xdc else hl_verilog
    rows = []
    for n, t in res:
        stripped = t.lstrip(" ")
        ind = len(t) - len(stripped)
        body = hl(stripped) if stripped else "&nbsp;"
        rows.append(
            f"<div class='cl'><span class='no'>{n if t else ''}</span>"
            f"<span class='tx' style='padding-left:{ind + 2}ch;text-indent:-2ch'>{body}</span></div>")
    return "\n".join(rows), len(res)


def build_file_section(sec_no, f):
    path = os.path.join(ROOT, f["path"])
    is_xdc = path.lower().endswith(".xdc")
    code = strip_lines(path)
    code_lines = {n for n, t in code if t != ""}
    covered = {}
    parts = []
    parts.append(f"<section class='file'>")
    parts.append(f"<h2 id='s{sec_no}'><span class='secno'>{sec_no}</span>{html.escape(f['title'])}</h2>")
    parts.append(f"<div class='path'>{html.escape(f['path'])}</div>")
    if f.get("intro"):
        parts.append(f"<div class='intro'>{markup(f['intro'])}</div>")
    parts.append("<div class='colhead'><div>코드 (주석 제거, 줄 번호 = 원본 파일)</div><div>해설</div></div>")
    for k, ch in enumerate(f["chunks"], 1):
        a, b, title, body = ch
        sel = [(n, t) for n, t in code if a <= n <= b]
        for n, t in sel:
            if t != "":
                if n in covered:
                    raise SystemExit(f"{f['path']}: line {n} in two chunks")
                covered[n] = k
        cb, nlines = code_block(sel, is_xdc)
        avoid = " avoid" if (nlines <= 30 and len(body) <= 1100) else ""
        parts.append(
            f"<div class='row{avoid}'><div class='code'>{cb}</div>"
            f"<div class='cmt'><h4><span class='chno'>{sec_no}.{k}</span>{html.escape(title)}"
            f"<span class='lines'>L{a}–{b}</span></h4>{markup(body)}</div></div>")
    missing = sorted(code_lines - set(covered))
    if missing:
        raise SystemExit(f"{f['path']}: code lines not covered by any chunk: {missing}")
    parts.append("</section>")
    return "\n".join(parts)


CSS = r"""
@page {
  size: A4;
  margin: 17mm 13mm 15mm 13mm;
  @top-left   { content: "사거리 신호등 제어기 · 소스 코드 해설서"; font: 7.5pt 'Noto Sans KR'; color: #777; }
  @top-right  { content: "Final_Project"; font: 7.5pt 'Noto Sans KR'; color: #777; }
  @bottom-center { content: counter(page); font: 8pt 'Noto Serif KR'; color: #444; }
}
@page :first { @top-left { content: none; } @top-right { content: none; } @bottom-center { content: none; } }
* { box-sizing: border-box; }
html { -webkit-print-color-adjust: exact; print-color-adjust: exact; }
body { font-family: 'Noto Serif KR', 'Batang', serif; font-size: 8.9pt; line-height: 1.55; color: #1a1a1a; margin: 0; }
h1, h2, h3, h4, h5, .colhead, .tag, .path, th { font-family: 'Noto Sans KR', 'Malgun Gothic', sans-serif; }
code, pre, .code { font-family: Consolas, 'D2Coding', monospace; }

/* cover */
.cover { height: 255mm; display: flex; flex-direction: column; justify-content: center; text-align: center; break-after: page; }
.cover .kicker { font: 600 10pt 'Noto Sans KR'; letter-spacing: .25em; color: #666; }
.cover h1 { font-size: 25pt; margin: 6mm 0 3mm; font-weight: 700; letter-spacing: -.01em; }
.cover .sub { font-size: 12pt; color: #333; }
.cover hr { width: 40mm; border: 0; border-top: 1.2pt solid #222; margin: 9mm auto; }
.cover table { margin: 0 auto; font-size: 9.5pt; border-collapse: collapse; text-align: left; }
.cover td { padding: 1.2mm 4mm; }
.cover td:first-child { color: #666; font-family: 'Noto Sans KR'; }

/* toc */
.toc { break-after: page; }
.toc h2 { border: 0; }
.toc ol { list-style: none; padding: 0; font-size: 10pt; }
.toc li { padding: 1.3mm 0; border-bottom: .4pt dotted #bbb; display: flex; gap: 4mm; }
.toc .n { width: 10mm; font-family: 'Noto Sans KR'; font-weight: 600; }
.toc .d { color: #666; font-size: 8.5pt; margin-left: auto; }

/* headings */
h2 { font-size: 15pt; margin: 0 0 1mm; padding-bottom: 1.5mm; border-bottom: 1.2pt solid #222; font-weight: 700; }
h2 .secno { display: inline-block; min-width: 9mm; color: #555; }
h3 { font-size: 11pt; margin: 6mm 0 2mm; }
section.text { break-before: page; }
section.file { break-before: page; }
section.file.cont { break-before: auto; margin-top: 9mm; }
h2, .path, .intro, .colhead { break-after: avoid; }
.path { font-size: 7.8pt; color: #666; margin: 1mm 0 3mm; }
.intro { margin-bottom: 4mm; }
.intro p { margin: 1.2mm 0; }

/* two columns */
.colhead { display: grid; grid-template-columns: 59% 41%; font-size: 7.5pt; color: #666;
           border-bottom: .6pt solid #999; padding-bottom: .8mm; }
.colhead div:last-child { padding-left: 4mm; }
.row { display: grid; grid-template-columns: 59% 41%; border-bottom: .5pt solid #d6d6d6; }
.row.avoid { break-inside: avoid; }
.code { background: #f6f6f3; padding: 2mm 1.5mm 2mm 0; font-size: 6.9pt; line-height: 1.38;
        border-right: .6pt solid #c9c9c4; }
.cl { display: grid; grid-template-columns: 7mm 1fr; }
.cl .no { color: #9a9a94; text-align: right; padding-right: 1.6mm; user-select: none; }
.cl .tx { white-space: pre-wrap; overflow-wrap: anywhere; display: block; }
.code .k { color: #1d3f8a; font-weight: 700; }
.code .n { color: #8a2a12; }
.code .s { color: #1f6a2a; }
.code .d { color: #6a2a8a; }
.cmt { padding: 2mm 0 3mm 4mm; font-size: 8.3pt; line-height: 1.55; }
.cmt h4 { font-size: 9pt; margin: 0 0 1.5mm; display: flex; align-items: baseline; gap: 2mm; }
.cmt h4 .chno { color: #777; font-weight: 600; }
.cmt h4 .lines { margin-left: auto; font-weight: 400; font-size: 7pt; color: #999; }
.cmt p { margin: 1mm 0; }
.cmt ul, .cmt ol, .intro ul, .intro ol, .text ul, .text ol { margin: .6mm 0 1.2mm; padding-left: 4.5mm; }
.cmt li, .intro li, .text li { margin: .3mm 0; }
h5 { font-size: 8.6pt; margin: 2.2mm 0 .8mm; }
p.tg { margin: 1.6mm 0 .6mm; }
.tag { display: inline-block; font-size: 6.8pt; font-weight: 700; padding: .1mm 1.4mm; border-radius: 1mm;
       margin-right: 1mm; vertical-align: 1px; color: #fff; }
.t-use { background: #2f4f86; } .t-how { background: #3c7a4a; } .t-why { background: #9a4a1e; }
.t-note { background: #777; } .t-val { background: #5a4a8a; } .t-warn { background: #b02a2a; }
code { font-size: .92em; background: #efefea; padding: 0 .6mm; border-radius: .6mm; }
table.mt { border-collapse: collapse; margin: 1.2mm 0 1.6mm; font-size: 7.6pt; line-height: 1.4; }
table.mt th, table.mt td { border: .5pt solid #bbb; padding: .5mm 1.4mm; vertical-align: top; }
table.mt th { background: #ecece8; font-weight: 600; }
pre.mini { font-size: 7pt; line-height: 1.35; background: #f6f6f3; padding: 1.5mm 2mm; margin: 1.2mm 0;
           white-space: pre; border-left: 1pt solid #c9c9c4; }

/* text sections (overview) */
.text p { margin: 1.6mm 0; }
.text table.mt { font-size: 8.2pt; }
.text pre.mini { font-size: 7.6pt; }
.fig { text-align: center; margin: 3mm 0; }
.fig .cap { font-size: 8pt; color: #555; margin-top: 1mm; }
"""


def build():
    secs = []
    toc = []
    no = 1
    for t in content.TEXT_SECTIONS:
        toc.append((no, t["title"], t.get("desc", "")))
        secs.append(f"<section class='text'><h2 id='s{no}'><span class='secno'>{no}</span>"
                    f"{html.escape(t['title'])}</h2>{t['html'] if 'html' in t else markup(t['body'])}</section>")
        no += 1
    for f in content.FILES:
        toc.append((no, f["title"], f["path"].split("/")[-1] if f.get("appendix") is None else f["path"].split("/")[-1]))
        secs.append(build_file_section(no, f))
        no += 1

    toc_html = "<section class='toc'><h2>목차</h2><ol>" + "".join(
        f"<li><span class='n'>{n}</span><span>{html.escape(t)}</span><span class='d'>{html.escape(d)}</span></li>"
        for n, t, d in toc) + "</ol></section>"

    doc = f"""<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8">
<title>Final_Project 소스 코드 해설서</title><style>{CSS}</style></head><body>
{content.COVER_HTML}
{toc_html}
{''.join(secs)}
</body></html>"""
    with open(OUT_HTML, "w", encoding="utf-8") as fp:
        fp.write(doc)

    browser = next((b for b in BROWSERS if os.path.exists(b)), None)
    if browser is None:
        raise SystemExit("Chrome / Edge not found")
    tmp_pdf = os.path.join(HERE, "_manual_tmp.pdf")
    subprocess.run([browser, "--headless=new", "--disable-gpu", "--no-pdf-header-footer",
                    f"--print-to-pdf={tmp_pdf}", "file:///" + OUT_HTML.replace("\\", "/")],
                   check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=180)
    os.replace(tmp_pdf, OUT_PDF)
    print("written:", OUT_PDF)


if __name__ == "__main__":
    build()
