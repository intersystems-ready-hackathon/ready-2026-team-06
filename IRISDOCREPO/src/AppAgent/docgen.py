"""
Document generator for Production Documentation Assistant.
Called from IRIS ObjectScript via $ZF to convert documentation text
into the requested file format (.txt, .pdf, .docx).

Usage: python3 docgen.py <format> <output_path> <text>
"""

import sys
import os
import re


def md_to_reportlab(text):
    """Convert markdown bold/italic markers to ReportLab XML tags."""
    text = re.sub(r'\*\*(.+?)\*\*', r'<b>\1</b>', text)
    text = re.sub(r'\*(.+?)\*', r'<i>\1</i>', text)
    return text


def generate_txt(text, output_path):
    # Strip markdown markers for plain text
    clean = re.sub(r'\*\*(.+?)\*\*', r'\1', text)
    clean = re.sub(r'\*(.+?)\*', r'\1', clean)
    with open(output_path, "w", encoding="utf-8") as f:
        f.write(clean)


def generate_pdf(text, output_path):
    from reportlab.lib.pagesizes import letter
    from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
    from reportlab.lib.units import inch
    from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer
    from reportlab.lib.enums import TA_LEFT

    doc = SimpleDocTemplate(
        output_path,
        pagesize=letter,
        rightMargin=inch,
        leftMargin=inch,
        topMargin=inch,
        bottomMargin=inch
    )

    styles = getSampleStyleSheet()

    body_style = ParagraphStyle(
        "Body",
        parent=styles["Normal"],
        fontSize=11,
        leading=16,
        alignment=TA_LEFT,
        spaceAfter=6
    )
    bullet_style = ParagraphStyle(
        "Bullet",
        parent=styles["Normal"],
        fontSize=11,
        leading=16,
        leftIndent=16,
        spaceAfter=4
    )
    h1_style = ParagraphStyle(
        "H1",
        parent=styles["Heading1"],
        fontSize=16,
        leading=20,
        spaceBefore=14,
        spaceAfter=6
    )
    h2_style = ParagraphStyle(
        "H2",
        parent=styles["Heading2"],
        fontSize=13,
        leading=18,
        spaceBefore=10,
        spaceAfter=4
    )
    h3_style = ParagraphStyle(
        "H3",
        parent=styles["Heading3"],
        fontSize=11,
        leading=16,
        spaceBefore=8,
        spaceAfter=4,
        fontName="Helvetica-Bold"
    )
    h4_style = ParagraphStyle(
        "H4",
        parent=styles["Normal"],
        fontSize=11,
        leading=16,
        spaceBefore=8,
        spaceAfter=4,
        fontName="Helvetica-Bold"
    )

    story = []
    for line in text.split("\n"):
        stripped = line.strip()
        if not stripped:
            story.append(Spacer(1, 6))
        elif stripped.startswith("#### "):
            story.append(Paragraph(stripped[5:], h4_style))
        elif stripped.startswith("### "):
            story.append(Paragraph(stripped[4:], h3_style))
        elif stripped.startswith("## "):
            story.append(Paragraph(stripped[3:], h2_style))
        elif stripped.startswith("# "):
            story.append(Paragraph(stripped[2:], h1_style))
        elif re.match(r'^\*\*[^*]+\*\*$', stripped):
            # Entirely **bold** line — treat as a component subheading
            heading_text = stripped[2:-2]
            story.append(Paragraph(heading_text, h3_style))
        elif re.match(r'^\d+\.\s+\*\*[^*]+\*\*$', stripped):
            # Numbered bold line e.g. "1. **TestFileIN**" — treat as subheading
            heading_text = re.sub(r'^\d+\.\s+\*\*([^*]+)\*\*$', r'\1', stripped)
            story.append(Paragraph(heading_text, h3_style))
        elif stripped.startswith("- ") or stripped.startswith("* "):
            content = md_to_reportlab(stripped[2:])
            story.append(Paragraph(f"• {content}", bullet_style))
        elif re.match(r'^\d+\.', stripped):
            content = md_to_reportlab(stripped)
            story.append(Paragraph(content, bullet_style))
        elif stripped.startswith("• "):
            content = md_to_reportlab(stripped[2:])
            story.append(Paragraph(f"• {content}", bullet_style))
        else:
            content = md_to_reportlab(stripped)
            story.append(Paragraph(content, body_style))

    doc.build(story)


def add_paragraph_with_bold(doc, text, style=None):
    """Add a paragraph to a DOCX document with inline **bold** support."""
    p = doc.add_paragraph(style=style) if style else doc.add_paragraph()
    parts = re.split(r'(\*\*.*?\*\*)', text)
    for part in parts:
        if part.startswith('**') and part.endswith('**'):
            run = p.add_run(part[2:-2])
            run.bold = True
        elif part.startswith('*') and part.endswith('*') and len(part) > 2:
            run = p.add_run(part[1:-1])
            run.italic = True
        else:
            p.add_run(part)
    return p


def generate_docx(text, output_path):
    from docx import Document
    from docx.shared import Pt

    doc = Document()

    style = doc.styles["Normal"]
    style.font.name = "Calibri"
    style.font.size = Pt(11)

    for line in text.split("\n"):
        stripped = line.strip()
        if not stripped:
            doc.add_paragraph()
        elif stripped.startswith("#### "):
            doc.add_heading(stripped[5:], level=4)
        elif stripped.startswith("### "):
            doc.add_heading(stripped[4:], level=3)
        elif stripped.startswith("## "):
            doc.add_heading(stripped[3:], level=2)
        elif stripped.startswith("# "):
            doc.add_heading(stripped[2:], level=1)
        elif re.match(r'^\*\*[^*]+\*\*$', stripped):
            # Entirely **bold** line — treat as a component subheading
            doc.add_heading(stripped[2:-2], level=3)
        elif re.match(r'^\d+\.\s+\*\*[^*]+\*\*$', stripped):
            # Numbered bold line e.g. "1. **TestFileIN**" — treat as subheading
            heading_text = re.sub(r'^\d+\.\s+\*\*([^*]+)\*\*$', r'\1', stripped)
            doc.add_heading(heading_text, level=3)
        elif stripped.startswith("- ") or stripped.startswith("* "):
            add_paragraph_with_bold(doc, stripped[2:], style="List Bullet")
        elif stripped.startswith("• "):
            add_paragraph_with_bold(doc, stripped[2:], style="List Bullet")
        elif re.match(r'^\d+\.', stripped):
            add_paragraph_with_bold(doc, stripped)
        else:
            add_paragraph_with_bold(doc, stripped)

    doc.save(output_path)


if __name__ == "__main__":
    fmt = sys.argv[1].lower()
    output_path = sys.argv[2]
    text_path = sys.argv[3]

    with open(text_path, "r", encoding="utf-8") as f:
        text = f.read()

    import unicodedata
    _apos = chr(39)
    _dquote = chr(34)
    _dash = chr(45)
    _po = chr(80) + chr(111)
    _safe = _apos + _dquote + chr(46) + chr(44) + chr(59) + chr(58) + chr(33) + chr(63)
    text = text.replace(chr(96), "")
    _replacements = {
        0x2018: _apos, 0x2019: _apos,
        0x201c: _dquote, 0x201d: _dquote,
        0x2032: _apos, 0x02bc: _apos,
        0x2013: _dash, 0x2014: _dash + _dash,
        0x2022: _dash,
    }
    _result = []
    for _ch in text:
        _code = ord(_ch)
        if _code in _replacements:
            _result.append(_replacements[_code])
        elif ord(_ch) > 127 and unicodedata.category(_ch) == _po and _ch not in _safe:
            _result.append(_apos)
        else:
            _result.append(_ch)
    text = "".join(_result)

    if fmt == "txt":
        generate_txt(text, output_path)
    elif fmt == "pdf":
        generate_pdf(text, output_path)
    elif fmt == "docx":
        generate_docx(text, output_path)
    else:
        print(f"Unsupported format: {fmt}", file=sys.stderr)
        sys.exit(1)

    print("OK")
