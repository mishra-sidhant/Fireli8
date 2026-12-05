"""Assemble labelled previews from Godot's review.gd stills and motion captures."""
import argparse
import io
import struct
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

FUELS = ("Wood", "Petrol", "Gas", "Cloth")
FORMS = ("Anchored fire", "Fire jet", "Fireball", "Ground line", "Fire blast")
LENGTHS = (72, 72, 72, 96, 108)


def face(size):
    for name in ("segoeui.ttf", "DejaVuSans.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default(size=size)


def boards(source, destination):
    w, h, gap = 448, 252, 6
    board = Image.new("RGB", (100 + 5*(w+gap), 46 + 4*(h+gap)), "#181a1d")
    draw = ImageDraw.Draw(board)
    for col, form in enumerate(FORMS):
        draw.text((100+col*(w+gap), 7), form, font=face(24), fill="white")
    lines = Image.new("RGB", (1924, 2*(540+46)+4), "#181a1d")
    labels = ImageDraw.Draw(lines)
    for row, fuel in enumerate(FUELS):
        y = 46+row*(h+gap)
        draw.text((12, y+h//2-16), fuel, font=face(24), fill="white")
        for col in range(5):
            with Image.open(source/f"{row}-{col}-00.png") as frame:
                board.paste(frame.resize((w, h), Image.Resampling.LANCZOS), (100+col*(w+gap), y))
                if col == 3:
                    x, top = (row%2)*964, (row//2)*590
                    lines.paste(frame.resize((960, 540), Image.Resampling.LANCZOS), (x, top))
                    labels.text((x+18, top+544), fuel, font=face(26), fill="white")
    board.save(destination/"Firelight-originals.jpg", quality=95, subsampling=0)
    lines.save(destination/"Firelight-ground-lines.jpg", quality=95, subsampling=0)


def encoder(path, frames, size, expected):
    import av
    from av.video.reformatter import ColorRange, Colorspace, VideoReformatter
    reformat = VideoReformatter()
    with av.open(str(path), "w", options={"movflags": "+faststart"}) as mux:
        video = mux.add_stream("libx264", rate=30)
        video.width, video.height = size
        video.pix_fmt = "yuv420p"
        video.options = {"crf": "16", "preset": "fast", "threads": "5"}
        video.codec_context.colorspace = video.codec_context.color_primaries = video.codec_context.color_range = 1
        video.codec_context.color_trc = 13
        for frame in frames:
            rgb = av.VideoFrame.from_image(frame)
            yuv = reformat.reformat(rgb, format="yuv420p", dst_colorspace=Colorspace.ITU709,
                                    src_color_range=ColorRange.JPEG, dst_color_range=ColorRange.MPEG)
            for packet in video.encode(yuv):
                mux.mux(packet)
        for packet in video.encode():
            mux.mux(packet)
    with av.open(str(path)) as verify:
        count = sum(1 for _ in verify.decode(video=0))
        if count != expected:
            raise ValueError(f"{path}: decoded {count} of {expected} frames")
    print(path.name, count, "verified frames", flush=True)


def comparison(reference, restored, dest):
    width, height = 448, 252
    margin, header, pair = 160, 52, 2*(height+4)+10
    board = Image.new("RGB", (margin+5*(width+4), header+4*pair), "#181a1d")
    draw = ImageDraw.Draw(board)
    for col, form in enumerate(FORMS):
        draw.text((margin+col*(width+4), 9), form, font=face(24), fill="white")
    for row, fuel in enumerate(FUELS):
        for side, (folder, label) in enumerate(((reference,"Original"), (restored,"Optimized"))):
            y = header+row*pair+side*(height+4)
            draw.text((14, y+height//2-30), fuel, font=face(25), fill="white")
            draw.text((14, y+height//2+6), label, font=face(20), fill="#c3c7cb")
            for col in range(5):
                with Image.open(folder/f"{row}-{col}-00.png") as frame:
                    board.paste(frame.resize((width,height),Image.Resampling.LANCZOS),
                                (margin+col*(width+4), y))
    board.save(dest/"Firelight-original-vs-optimized.jpg", quality=95, subsampling=0)


def films(source, dest):
    line_offsets = [[] for _ in FUELS]
    title_font = face(28)
    with (source/"gallery.mjpgs").open("rb") as data:
        def read_frame():
            length, = struct.unpack("<I", data.read(4))
            with Image.open(io.BytesIO(data.read(length))) as image:
                if image.size != (1920, 1080):
                    raise ValueError(image.size)
                return image.convert("RGB")

        def all_shots():
            for row, fuel in enumerate(FUELS):
                for col, form in enumerate(FORMS):
                    for _ in range(LENGTHS[col]):
                        if col == 3:
                            line_offsets[row].append(data.tell())
                        frame = read_frame()
                        draw = ImageDraw.Draw(frame, "RGBA")
                        draw.text((32, 1009), f"{fuel}   /   {form}", font=title_font,
                                  fill="white", stroke_width=2, stroke_fill=(0, 0, 0, 180))
                        yield frame
            if data.read(1):
                raise ValueError("Extra frames after gallery")

        def four_lines():
            for i in range(LENGTHS[3]):
                grid = Image.new("RGB", (1920, 1080))
                draw = ImageDraw.Draw(grid)
                for row, fuel in enumerate(FUELS):
                    data.seek(line_offsets[row][i])
                    x, y = row%2*960, row//2*540
                    grid.paste(read_frame().resize((960, 540), Image.Resampling.LANCZOS), (x, y))
                    draw.text((x+22, y+485), fuel, font=title_font, fill="white",
                              stroke_width=2, stroke_fill="#141414")
                yield grid

        encoder(dest/"Firelight-originals.mp4", all_shots(), (1920, 1080), 4*sum(LENGTHS))
        encoder(dest/"Firelight-ground-lines.mp4", four_lines(), (1920, 1080), LENGTHS[3])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["boards", "films", "comparison"])
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    parser.add_argument("--reference", type=Path)
    args = parser.parse_args()
    if args.action == "comparison":
        if not args.reference:
            parser.error("--reference requires original renderer stills")
        comparison(args.reference, args.source, args.destination)
    else:
        (boards if args.action == "boards" else films)(args.source, args.destination)
