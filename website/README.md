# Simplek website

`index.html`, `privacy.html` and `terms.html` are plain pages, deployed with the
web app by `.github/workflows/deploy-site.yml`.

## The app pictures

Every app picture in `screens/` and `sample-invoice.pdf` is made from the real
app with one command (website change request 29 Nov 2026, D1):

```
dart run tool/website_screens/make.dart
```

- It runs the real app screens against made-up data in
  `tool/website_screens/sample_data.dart` (Malnad Kitchen, made-up customers,
  masked bank account, a UPI ID that can't take money). Never the live database.
- It needs Python with `pypdfium2` and `Pillow` (`pip install pypdfium2 pillow`)
  to draw the invoice PDF and save WebP. If `python` isn't that Python, set
  `SIMPLEK_PYTHON` to its path first.
- Phone pictures are 390 × 844 and web pictures 1440 × 900, both at 2×. Each is
  saved as WebP (at most 120 KB) and PNG, with fixed names, so the page doesn't
  change when they're remade.
- Run it again after any change to how the app looks.
