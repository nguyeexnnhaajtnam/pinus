import io
import re
import subprocess
from dataclasses import dataclass
from pathlib import Path
from tempfile import TemporaryDirectory

import imageio_ffmpeg
from PIL import Image, ImageOps

from app.modules.media.storage import InvalidMedia

THUMBNAIL_EDGE = 384
IMAGE_FORMATS = {"image/jpeg": "JPEG", "image/png": "PNG", "image/webp": "WEBP"}


@dataclass(frozen=True)
class Processed:
    original: bytes
    thumbnail: bytes
    width: int
    height: int
    duration: float | None = None


def jpeg(image: Image.Image) -> bytes:
    buffer = io.BytesIO()
    image.save(buffer, "JPEG", quality=85)
    return buffer.getvalue()


def process_image(data: bytes, mime: str) -> Processed:
    try:
        with Image.open(io.BytesIO(data), formats=[IMAGE_FORMATS[mime]]) as image:
            if image.width * image.height > 24_000_000 or getattr(
                image, "is_animated", False
            ):
                raise InvalidMedia
            oriented = ImageOps.exif_transpose(image)
            rgba = oriented.convert("RGBA")
            clean = Image.new("RGB", rgba.size, "white")
            clean.paste(rgba, mask=rgba.getchannel("A"))
            width, height = clean.size
            original = jpeg(clean)
            clean.thumbnail((THUMBNAIL_EDGE, THUMBNAIL_EDGE), Image.Resampling.LANCZOS)
            return Processed(original, jpeg(clean), width, height)
    except (OSError, ValueError, Image.DecompressionBombError) as exc:
        raise InvalidMedia from exc


def ffmpeg(source: Path, *arguments: str) -> subprocess.CompletedProcess:
    try:
        return subprocess.run(
            [
                imageio_ffmpeg.get_ffmpeg_exe(),
                "-nostdin",
                "-hide_banner",
                "-xerror",
                "-threads",
                "1",
                "-filter_threads",
                "1",
                "-protocol_whitelist",
                "file,pipe",
                "-f",
                "mov",
                "-i",
                str(source),
                *arguments,
            ],
            stdin=subprocess.DEVNULL,
            capture_output=True,
            timeout=20,
            check=True,
        )
    except (OSError, RuntimeError, subprocess.SubprocessError) as exc:
        raise InvalidMedia from exc


def process_video(data: bytes, max_seconds: int) -> Processed:
    if len(data) < 16 or data[4:8] != b"ftyp":
        raise InvalidMedia
    with TemporaryDirectory(prefix="pinus-media-") as directory:
        source = Path(directory) / "source.mp4"
        source.write_bytes(data)
        probe = ffmpeg(
            source, "-map", "0:v:0", "-t", "0", "-c", "copy", "-f", "null", "-"
        )
        metadata = probe.stderr.decode(errors="replace").split("Output #", 1)[0]
        duration = re.search(r"Duration: (\d+):(\d+):(\d+\.\d+)", metadata)
        geometry = re.search(r"Video: h264\b[^\n]*?\b(\d{2,5})x(\d{2,5})\b", metadata)
        if not duration or not geometry:
            raise InvalidMedia
        hours, minutes, seconds = map(float, duration.groups())
        length = hours * 3600 + minutes * 60 + seconds
        width, height = map(int, geometry.groups())
        if (
            not 0 < length <= max_seconds
            or max(width, height) > 4096
            or width * height > 9_000_000
        ):
            raise InvalidMedia
        # Strip metadata and unrelated tracks while preserving the original video and AAC audio.
        output = Path(directory) / "validated.mp4"
        ffmpeg(
            source,
            "-map",
            "0:v:0",
            "-map",
            "0:a:0?",
            "-map_metadata",
            "-1",
            "-map_chapters",
            "-1",
            "-c:v",
            "copy",
            "-c:a",
            "aac",
            "-movflags",
            "+faststart",
            str(output),
        )
        preview = ffmpeg(
            output,
            "-map",
            "0:v:0",
            "-frames:v",
            "1",
            "-vf",
            f"scale={THUMBNAIL_EDGE}:{THUMBNAIL_EDGE}:force_original_aspect_ratio=decrease",
            "-f",
            "image2pipe",
            "-c:v",
            "mjpeg",
            "pipe:1",
        ).stdout
        if not preview:
            raise InvalidMedia
        return Processed(output.read_bytes(), preview, width, height, length)


def process(data: bytes, mime: str, max_seconds: int) -> Processed:
    if mime in IMAGE_FORMATS:
        return process_image(data, mime)
    if mime == "video/mp4":
        return process_video(data, max_seconds)
    raise InvalidMedia
