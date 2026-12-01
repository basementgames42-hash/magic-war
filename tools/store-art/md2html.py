# Converts the simple Markdown in docs/legal into a print-ready HTML page.
# Usage: python md2html.py input.md output.html
import html, re, sys

src, dst = sys.argv[1], sys.argv[2]
lines = open(src, encoding="utf8").read().replace("\r", "").split("\n")

def inline(text):
    t = html.escape(text, quote=False)
    t = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", t)
    t = re.sub(r"`([^`]+)`", r"<code>\1</code>", t)
    t = re.sub(r"(\[[A-Z ]+\])", r'<mark>\1</mark>', t)
    t = re.sub(r"(https?://[^\s<)]+[^\s<).,])", r'<a href="\1">\1</a>', t)
    return t

out, para, items = [], [], []   # items: (level, text)
in_contact = False

def flush_para():
    global para
    if para:
        out.append("<p>%s</p>" % inline(" ".join(para)))
        para = []

def flush_list():
    global items
    if not items:
        return
    parts, open_sub = ["<ul>"], False
    for level, text in items:
        if level == 0:
            if open_sub:
                parts.append("</li></ul>"); open_sub = False
            if parts[-1] != "<ul>":
                parts.append("</li>")
        elif not open_sub:
            parts.append("<ul>"); open_sub = True
        else:
            parts.append("</li>")
        parts.append("<li>" + inline(text))
    if open_sub:
        parts.append("</li></ul>")
    parts.append("</li></ul>")
    out.append("".join(parts))
    items = []

table = []

def flush_table():
    global table
    if not table:
        return
    rows = [[c.strip() for c in r.strip().strip("|").split("|")] for r in table
            if not re.match(r"^\|[\s:|-]+\|$", r.strip())]
    h = "".join("<th>%s</th>" % inline(c) for c in rows[0])
    body = "".join("<tr>%s</tr>" % "".join("<td>%s</td>" % inline(c) for c in r) for r in rows[1:])
    out.append("<table><thead><tr>%s</tr></thead><tbody>%s</tbody></table>" % (h, body))
    table = []

title = lines[0].lstrip("# ").strip()
for raw in lines:
    line = raw.rstrip()
    if line.startswith("|"):
        flush_para(); flush_list(); table.append(line); continue
    flush_table()
    if line.strip() == "---":
        flush_para(); flush_list(); out.append("<hr>"); continue
    if not line.strip():
        flush_para(); continue
    m = re.match(r"^(#{1,2}) (.*)", line)
    b = re.match(r"^( *)- (.*)", line)
    if m:
        flush_para(); flush_list()
        tag = "h1" if m.group(1) == "#" else "h2"
        in_contact = tag == "h2" and m.group(2).endswith("Contact")
        out.append("<%s>%s</%s>" % (tag, inline(m.group(2)), tag))
    elif b:
        flush_para()
        items.append((min(len(b.group(1)) // 2, 1), b.group(2)))
    elif re.match(r"^ {2,}\S", line) and items:
        level, text = items[-1]
        items[-1] = (level, text + " " + line.strip())
    elif in_contact:
        flush_para(); flush_list()
        out.append('<p class="addr">%s</p>' % inline(line.strip()))
    else:
        flush_list()
        para.append(line.strip())
flush_para(); flush_list(); flush_table()

page = """<!doctype html><html><head><meta charset="utf-8"><title>%s</title>
<style>
@page { size: Letter; margin: 0.9in 1in; }
body { font-family: Calibri, "Segoe UI", Arial, sans-serif; font-size: 11pt; line-height: 1.45; color: #1d1d1d; }
h1 { font-size: 22pt; color: #1F2A44; margin: 0 0 14pt; padding-bottom: 6pt; border-bottom: 2.5pt solid #C9A227; }
h2 { font-size: 14pt; color: #1F2A44; margin: 18pt 0 6pt; page-break-after: avoid; }
p { margin: 0 0 8pt; }
p.addr { margin: 0; }
ul { margin: 0 0 8pt; padding-left: 22pt; }
li { margin: 0 0 4pt; }
mark { background: #fff176; padding: 0 1pt; }
table { border-collapse: collapse; width: 100%%; margin: 4pt 0 10pt; font-size: 9.5pt; page-break-inside: auto; }
th, td { border: 0.75pt solid #b9b9b9; padding: 4pt 6pt; vertical-align: top; text-align: left; }
th { background: #eef1f6; color: #1F2A44; }
tr { page-break-inside: avoid; }
code { font-family: Consolas, monospace; font-size: 9.5pt; background: #f2f2f2; padding: 0 2pt; }
hr { border: 0; border-top: 1.5pt solid #C9A227; margin: 18pt 0; }
a { color: #1F4FA0; text-decoration: none; word-break: break-all; }
</style></head><body>
%s
</body></html>""" % (html.escape(title), "\n".join(out))
open(dst, "w", encoding="utf8").write(page)
print("wrote", dst)
