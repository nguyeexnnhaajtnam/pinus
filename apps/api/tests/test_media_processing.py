import io

import pytest
from PIL import Image

from app.modules.media import processing
from app.modules.media.storage import InvalidMedia


def oriented_jpeg():
    output = io.BytesIO()
    exif = Image.Exif()
    exif[274] = 6
    exif[270] = "Private description"
    Image.new("RGB", (900, 450), "red").save(output, "JPEG", exif=exif)
    return output.getvalue()


def test_image_orientation_thumbnail_bound_and_metadata_removal():
    result = processing.process_image(oriented_jpeg(), "image/jpeg")
    assert (result.width, result.height) == (450, 900)
    with Image.open(io.BytesIO(result.original)) as image:
        assert not image.getexif()
        assert image.size == (450, 900)
    with Image.open(io.BytesIO(result.thumbnail)) as image:
        assert not image.getexif()
        assert image.size == (192, 384)


def test_thumbnail_failure_rejects_processing(monkeypatch):
    jpeg = processing.jpeg

    def broken_thumbnail(image):
        if max(image.size) <= processing.THUMBNAIL_EDGE:
            raise OSError("thumbnail encoder failed")
        return jpeg(image)

    monkeypatch.setattr(processing, "jpeg", broken_thumbnail)
    with pytest.raises(InvalidMedia):
        processing.process_image(oriented_jpeg(), "image/jpeg")
