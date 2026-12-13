"""Turns a PDF's pages into raw RGBA files, for the website pictures.

python pdf_pages.py <file.pdf> <dpi> <out_prefix>
Writes <out_prefix>-<n>.rgba and prints "width height" per page.
Needs: pip install pypdfium2 pillow
"""
import sys

import pypdfium2 as pdfium

pdf = pdfium.PdfDocument(sys.argv[1])
scale = float(sys.argv[2]) / 72
for n, page in enumerate(pdf):
    image = page.render(scale=scale).to_pil().convert("RGBA")
    with open(f"{sys.argv[3]}-{n}.rgba", "wb") as out:
        out.write(image.tobytes())
    print(image.width, image.height)
