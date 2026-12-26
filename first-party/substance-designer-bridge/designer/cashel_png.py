# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.substance-designer-bridge.txt.
"""Read the PNG maps Designer saves and write the ones a GLB carries.

Written from scratch from the PNG specification. It uses only Python's own
modules, and numpy when the app's Python has it, which only makes it faster.
"""

import struct
import zlib

SIGNATURE = b"\x89PNG\r\n\x1a\n"
# Colour type: how many numbers each pixel has.
CHANNELS = {0: 1, 2: 3, 4: 2, 6: 4}
MOST_SIDE = 8192


class PngProblem(Exception):
    """A plain message, with no path, that may be shown in Studio."""


def require(condition, message="Designer saved a map this plugin cannot read."):
    if not condition:
        raise PngProblem(message)


class Picture:
    """An 8-bit picture: width, height, channels and its rows of bytes."""

    def __init__(self, width, height, channels, pixels):
        require(len(pixels) == width * height * channels)
        self.width, self.height, self.channels, self.pixels = width, height, channels, pixels

    def plane(self, index):
        """One channel as width × height bytes."""
        return bytes(self.pixels[index::self.channels])

    def grey(self):
        """The picture's first channel, which is its grey for a grey map."""
        return self.plane(0)


def _numpy():
    try:
        import numpy
    except ImportError:
        return None
    return numpy


def _paeth(a, b, c):
    p = a + b - c
    pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
    if pa <= pb and pa <= pc:
        return a
    return b if pb <= pc else c


def _unfilter(data, height, stride, step):
    """Undo PNG's row filters. Returns height × stride bytes."""
    require(len(data) == height * (stride + 1))
    out = bytearray(height * stride)
    previous = bytearray(stride)
    numpy = _numpy()
    for row in range(height):
        start = row * (stride + 1)
        kind = data[start]
        line = bytearray(data[start + 1:start + 1 + stride])
        if kind == 0:
            pass
        elif kind == 2:
            if numpy is not None:
                line = bytearray((numpy.frombuffer(bytes(line), numpy.uint8)
                                  + numpy.frombuffer(bytes(previous), numpy.uint8)).tobytes())
            else:
                for i in range(stride):
                    line[i] = (line[i] + previous[i]) & 255
        elif kind == 1:
            for i in range(step, stride):
                line[i] = (line[i] + line[i - step]) & 255
        elif kind == 3:
            for i in range(stride):
                left = line[i - step] if i >= step else 0
                line[i] = (line[i] + ((left + previous[i]) >> 1)) & 255
        elif kind == 4:
            for i in range(stride):
                left = line[i - step] if i >= step else 0
                corner = previous[i - step] if i >= step else 0
                line[i] = (line[i] + _paeth(left, previous[i], corner)) & 255
        else:
            require(False)
        out[row * stride:(row + 1) * stride] = line
        previous = line
    return out


def read(data):
    """A PNG's pixels as an 8-bit Picture. 16-bit maps keep their top byte."""
    require(data[:8] == SIGNATURE)
    at, header, idat = 8, None, []
    while at + 12 <= len(data):
        length, kind = struct.unpack(">I4s", data[at:at + 8])
        body = data[at + 8:at + 8 + length]
        require(len(body) == length)
        if kind == b"IHDR":
            header = struct.unpack(">IIBBBBB", body)
        elif kind == b"IDAT":
            idat.append(body)
        elif kind == b"IEND":
            break
        at += 12 + length
    require(header is not None and idat)
    width, height, depth, colour, compression, filtering, interlace = header
    require(colour in CHANNELS and depth in (8, 16) and compression == 0 and filtering == 0,
            "Designer saved a map in a kind of PNG this plugin cannot read. "
            "Set the graph's outputs to 8 or 16 bits.")
    require(interlace == 0 and 0 < width <= MOST_SIDE and 0 < height <= MOST_SIDE)
    channels = CHANNELS[colour]
    step = channels * depth // 8
    stride = width * step
    try:
        raw = zlib.decompressobj().decompress(b"".join(idat), height * (stride + 1) + 1)
    except zlib.error:
        require(False)
    pixels = _unfilter(raw, height, stride, step)
    if depth == 16:
        pixels = pixels[0::2]
    return Picture(width, height, channels, bytes(pixels))


def write(width, height, channels, pixels):
    """An 8-bit PNG with no filter, which every reader takes."""
    require(channels in (3, 4) and len(pixels) == width * height * channels)
    stride = width * channels
    rows = b"".join(b"\x00" + pixels[row * stride:(row + 1) * stride] for row in range(height))

    def chunk(kind, body):
        return (struct.pack(">I", len(body)) + kind + body
                + struct.pack(">I", zlib.crc32(kind + body) & 0xFFFFFFFF))

    header = struct.pack(">IIBBBBB", width, height, 8, 6 if channels == 4 else 2, 0, 0, 0)
    return SIGNATURE + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(rows, 6)) + chunk(b"IEND", b"")


def _interleave(planes):
    """Planes of equal size as one run of pixels."""
    numpy = _numpy()
    if numpy is not None:
        return numpy.stack([numpy.frombuffer(p, numpy.uint8) for p in planes], axis=1).tobytes()
    out = bytearray(len(planes[0]) * len(planes))
    for index, plane in enumerate(planes):
        out[index::len(planes)] = plane
    return bytes(out)


def _same_size(pictures):
    sizes = {(p.width, p.height) for p in pictures if p is not None}
    require(len(sizes) == 1, "The graph's outputs have different sizes. Give them all one size.")
    return sizes.pop()


def colour(picture):
    """A colour map as RGB, or RGBA when it has see-through parts."""
    width, height = picture.width, picture.height
    if picture.channels in (3, 4):
        planes = [picture.plane(i) for i in range(3)]
    else:
        planes = [picture.plane(0)] * 3
    alpha = None
    if picture.channels in (2, 4):
        alpha = picture.plane(picture.channels - 1)
        if alpha.count(255) == len(alpha):
            alpha = None
    if alpha is not None:
        planes.append(alpha)
    return write(width, height, len(planes), _interleave(planes))


def packed(roughness, metallic, occlusion=None):
    """glTF's map for roughness (green) and metallic (blue), with occlusion red."""
    width, height = _same_size([roughness, metallic, occlusion])
    full = b"\xff" * (width * height)
    planes = [occlusion.grey() if occlusion is not None else full,
              roughness.grey() if roughness is not None else full,
              metallic.grey() if metallic is not None else bytes(width * height)]
    return write(width, height, 3, _interleave(planes))


def normal(picture, directx):
    """A normal map facing glTF's way, which is OpenGL's: green points up."""
    require(picture.channels in (3, 4), "The graph's normal output must be a colour map.")
    green = picture.plane(1)
    if directx:
        green = bytes(255 - value for value in green) if _numpy() is None else (
            (255 - _numpy().frombuffer(green, _numpy().uint8)).astype(_numpy().uint8).tobytes())
    return write(picture.width, picture.height, 3,
                 _interleave([picture.plane(0), green, picture.plane(2)]))
