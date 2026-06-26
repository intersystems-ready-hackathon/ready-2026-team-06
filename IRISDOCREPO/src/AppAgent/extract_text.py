"""
Extracts plain text from an uploaded template file.
Supports .txt, .docx, and .pdf formats.
Called from IRIS ObjectScript via $ZF.

Usage: python3 extract_text.py <file_path> <output_path>
"""

import sys
import os


def extract_txt(path):
    with open(path, "r", encoding="utf-8", errors="ignore") as f:
        return f.read()


def extract_docx(path):
    from docx import Document
    doc = Document(path)
    parts = []
    heading_map = {
        "Heading 1": "# ",
        "Heading 2": "## ",
        "Heading 3": "### ",
        "Heading 4": "#### ",
        "Title": "# ",
    }
    for para in doc.paragraphs:
        text = para.text.strip()
        if not text:
            continue
        prefix = heading_map.get(para.style.name, "")
        parts.append(prefix + text)
    return "\n".join(parts)


def extract_pdf(path):
    from pypdf import PdfReader
    reader = PdfReader(path)
    parts = []
    for page in reader.pages:
        text = page.extract_text()
        if text:
            parts.append(text)
    return "\n".join(parts)


if __name__ == "__main__":
    file_path = sys.argv[1]
    output_path = sys.argv[2]

    ext = os.path.splitext(file_path)[1].lower().lstrip(".")

    if ext == "txt":
        text = extract_txt(file_path)
    elif ext == "docx":
        text = extract_docx(file_path)
    elif ext == "pdf":
        text = extract_pdf(file_path)
    else:
        print(f"Unsupported format: {ext}", file=sys.stderr)
        sys.exit(1)

    with open(output_path, "w", encoding="utf-8") as f:
        f.write(text)

    print("OK")
