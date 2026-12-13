"""Second half of the website pictures: makes invoice-page-1 from the sample
PDF, then saves every picture as WebP (at most 120 KB) and PNG in
website/screens/, and the PDF as website/sample-invoice.pdf.

python tool/website_screens/finish.py <pictures folder>
Needs: pip install pypdfium2 pillow
"""
import io
import shutil
import sys
from pathlib import Path

import pypdfium2 as pdfium
from PIL import Image

LIMIT = 120 * 1024
source = Path(sys.argv[1])
screens = Path("website/screens")
screens.mkdir(parents=True, exist_ok=True)

# The invoice, page 1, 1240 px wide.
pdf = pdfium.PdfDocument(source / "sample-invoice.pdf")
page = pdf[0]
page.render(scale=1240 / page.get_width()).to_pil().save(source / "invoice-page-1.png")
shutil.copyfile(source / "sample-invoice.pdf", "website/sample-invoice.pdf")


def webp(image, path):
    """Quality 82 if it fits in 120 KB, else less, else a little smaller."""
    for scale in (1, 0.85, 0.7):
        sized = image if scale == 1 else image.resize(
            (round(image.width * scale), round(image.height * scale)),
            Image.LANCZOS,
        )
        for quality in (82, 76, 70, 64, 58):
            data = io.BytesIO()
            sized.save(data, "WEBP", quality=quality, method=6)
            if data.tell() <= LIMIT:
                path.write_bytes(data.getvalue())
                return sized.size, quality, data.tell()
    raise SystemExit(f"{path.name} is over 120 KB")


names = sorted(p.stem for p in source.glob("*.png") if p.stem[:2] in ("m-", "w-"))
names.append("invoice-page-1")
for name in names:
    image = Image.open(source / f"{name}.png").convert("RGB")
    size, quality, length = webp(image, screens / f"{name}.webp")
    # The PNG fallback at the WebP's size, with fewer colours to stay small.
    image.resize(size, Image.LANCZOS).quantize(256).save(
        screens / f"{name}.png", optimize=True
    )
    print(f"{name}: {size[0]}x{size[1]}, WebP q{quality} {length // 1024} KB")
