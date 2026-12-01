// Converts the simple Markdown used in docs/legal (#, ##, paragraphs, "- "
// bullets with optional two-space nesting, **bold**) into a styled .docx.
// Usage: node md2docx.js input.md output.docx
const fs = require("fs");
const {
  Document, Packer, Paragraph, TextRun, HeadingLevel, AlignmentType,
  LevelFormat, Footer, PageNumber, BorderStyle,
} = require("docx");

const [, , input, output] = process.argv;
const lines = fs.readFileSync(input, "utf8").replace(/\r/g, "").split("\n");

const FONT = "Calibri";

function runs(text, base = {}) {
  // Split on **bold** markers; highlight [PLACEHOLDERS] so they are easy to find.
  const out = [];
  const parts = text.split(/(\*\*[^*]+\*\*)/g).filter((p) => p !== "");
  for (const part of parts) {
    const bold = part.startsWith("**") && part.endsWith("**");
    const body = bold ? part.slice(2, -2) : part;
    for (const piece of body.split(/(\[[A-Z ]+\])/g).filter((p) => p !== "")) {
      const placeholder = /^\[[A-Z ]+\]$/.test(piece);
      out.push(new TextRun({
        text: piece, bold: bold || base.bold, font: FONT,
        highlight: placeholder ? "yellow" : undefined,
      }));
    }
  }
  return out;
}

const children = [];
let para = [];
let inContact = false;
function flush() {
  if (para.length) {
    children.push(new Paragraph({ children: runs(para.join(" ")), spacing: { after: 160 } }));
    para = [];
  }
}

for (const raw of lines) {
  const line = raw.trimEnd();
  if (line.trim() === "") { flush(); continue; }
  let m;
  if ((m = line.match(/^# (.*)/))) {
    flush();
    children.push(new Paragraph({ heading: HeadingLevel.TITLE, children: runs(m[1]) }));
  } else if ((m = line.match(/^## (.*)/))) {
    flush();
    inContact = /Contact$/.test(m[1]);
    children.push(new Paragraph({ heading: HeadingLevel.HEADING_1, children: runs(m[1]) }));
  } else if ((m = line.match(/^( *)- (.*)/))) {
    flush();
    const level = Math.min(Math.floor(m[1].length / 2), 1);
    children.push(new Paragraph({
      numbering: { reference: "bullets", level }, children: runs(m[2]), spacing: { after: 80 },
    }));
  } else if (/^ {2,}\S/.test(line) && children.length && para.length === 0) {
    // Continuation of the previous bullet (a wrapped line): append to it.
    const lastBullet = children[children.length - 1];
    lastBullet.addChildElement(new TextRun({ text: " ", font: FONT }));
    for (const r of runs(line.trim())) lastBullet.addChildElement(r);
  } else if (inContact) {
    // Address block: one line per paragraph, tight spacing.
    flush();
    children.push(new Paragraph({ children: runs(line.trim()), spacing: { after: 0 } }));
  } else {
    para.push(line.trim());
  }
}
flush();

const doc = new Document({
  creator: "[BUSINESS NAME]",
  title: lines[0].replace(/^# /, ""),
  styles: {
    default: { document: { run: { font: FONT, size: 22 } } },
    paragraphStyles: [
      { id: "Title", name: "Title", basedOn: "Normal", next: "Normal",
        run: { font: FONT, size: 40, bold: true, color: "1F2A44" },
        paragraph: { spacing: { before: 0, after: 240 }, keepNext: true,
          border: { bottom: { style: BorderStyle.SINGLE, size: 8, color: "C9A227", space: 6 } } } },
      { id: "Heading1", name: "Heading 1", basedOn: "Normal", next: "Normal", quickFormat: true,
        run: { font: FONT, size: 28, bold: true, color: "1F2A44" },
        paragraph: { spacing: { before: 300, after: 120 }, keepNext: true, outlineLevel: 0 } },
    ],
  },
  numbering: {
    config: [{
      reference: "bullets",
      levels: [
        { level: 0, format: LevelFormat.BULLET, text: "•", alignment: AlignmentType.LEFT,
          style: { paragraph: { indent: { left: 720, hanging: 360 } } } },
        { level: 1, format: LevelFormat.BULLET, text: "◦", alignment: AlignmentType.LEFT,
          style: { paragraph: { indent: { left: 1440, hanging: 360 } } } },
      ],
    }],
  },
  sections: [{
    properties: {
      page: { size: { width: 12240, height: 15840 },
        margin: { top: 1440, right: 1440, bottom: 1440, left: 1440 } },
    },
    footers: {
      default: new Footer({ children: [new Paragraph({
        alignment: AlignmentType.CENTER,
        children: [new TextRun({ children: ["Page ", PageNumber.CURRENT, " of ", PageNumber.TOTAL_PAGES],
          font: FONT, size: 18, color: "777777" })],
      })] }),
    },
    children,
  }],
});

Packer.toBuffer(doc).then((buf) => { fs.writeFileSync(output, buf); console.log("wrote", output); });
