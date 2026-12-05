"""Create a separate runnable original renderer using the current, byte-identical art."""
import argparse
import shutil
import zipfile
from pathlib import Path


def create(destination):
    project = Path(__file__).resolve().parents[1]
    destination = destination.resolve()
    if destination.is_relative_to(project) or destination.exists():
        raise ValueError("Choose a new directory outside the Firelight project")
    destination.mkdir(parents=True)
    for item in ("project.godot", "gallery.tscn", "gallery.gd", "gallery_floor.gdshader"):
        shutil.copy2(project/item, destination/item)
    shutil.copytree(project/"fire", destination/"fire")
    (destination/"tools").mkdir()
    shutil.copy2(project/"tools/review.gd", destination/"tools/review.gd")
    with zipfile.ZipFile(project/"tools/original-renderer.zip") as originals:
        for item in originals.namelist():
            target = (destination/item).resolve()
            if not target.is_relative_to(destination):
                raise ValueError(item)
            target.write_bytes(originals.read(item))
    print(destination)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path)
    create(parser.parse_args().destination)
