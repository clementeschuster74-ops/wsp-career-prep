"""Compare profile-backend outputs from two revisions, including PDF geometry."""
import argparse
import json
from pathlib import Path
from zipfile import ZipFile

import pdfplumber
import pypdfium2 as pdfium


def imported_content(value):
    # Imports intentionally allocate new object IDs and wall-clock timestamps.
    # Compare every other field; never normalize document text/layout/warnings.
    if isinstance(value, dict):
        return {key: imported_content(item) for key, item in value.items()
                if key not in {'id', 'createdAt', 'updatedAt'}}
    if isinstance(value, list):
        return [imported_content(item) for item in value]
    return value


def pdf_geometry(path):
    with pdfplumber.open(path) as pdf:
        return [{'size': [page.width, page.height],
                 'chars': [{key: char[key] for key in ('text', 'x0', 'x1', 'top', 'bottom', 'fontname', 'size')}
                           for char in page.chars],
                 'images': [{key: image[key] for key in ('x0', 'x1', 'top', 'bottom', 'width', 'height')}
                            for image in page.images]}
                for page in pdf.pages]


def pdf_pixels(path):
    with pdfium.PdfDocument(path) as document:
        pixels = []
        for index in range(len(document)):
            page = document[index]
            bitmap = page.render(scale=1.5)
            try:
                image = bitmap.to_pil()
                pixels.append((image.size, image.tobytes()))
            finally:
                bitmap.close()
                page.close()
        return pixels


def compare(before, after):
    baseline = json.loads((before / 'measurements.json').read_text())
    current = json.loads((after / 'measurements.json').read_text())
    assert len(baseline) == len(current)
    for run in range(len(baseline)):
        assert baseline[run]['errors'] == current[run]['errors'], 'Status codes/error bodies changed'
        with ZipFile(before / f'docx-{run}.bin') as left, ZipFile(after / f'docx-{run}.bin') as right:
            assert left.namelist() == right.namelist()
            for name in left.namelist():
                assert left.read(name) == right.read(name), f'DOCX part changed: {name}'
        for name in (f'pdf-{run}.bin', f'native-{run}.pdf'):
            assert pdf_geometry(before / name) == pdf_geometry(after / name), f'PDF content/fonts/geometry changed: {name}'
            assert pdf_pixels(before / name) == pdf_pixels(after / name), f'PDF pixels changed at 108 dpi: {name}'
        for name in (f'import-{run}.json', f'bootstrap-{run}.bin'):
            left, right = (json.loads((folder / name).read_bytes()) for folder in (before, after))
            if name.startswith('bootstrap'):
                # Only blankResume creates new metadata in bootstrap. All other
                # IDs, source records, capabilities and settings must match.
                left['blankResume'] = imported_content(left['blankResume'])
                right['blankResume'] = imported_content(right['blankResume'])
            else:
                left, right = imported_content(left), imported_content(right)
            assert left == right, f'API output changed: {name}'
    print(f'{len(baseline)} runs: DOCX archive parts, standard/native PDF content/fonts/geometry/pixels, '
          'bootstrap/import content and failure status/body equivalence passed. '
          'Only intentionally new import IDs/timestamps excluded.')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('before', type=Path)
    parser.add_argument('after', type=Path)
    args = parser.parse_args()
    compare(args.before, args.after)
