"""Build the installable 3ds Max MAXScript package with the Python standard library."""
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED

ROOT = Path(__file__).resolve().parent
out = ROOT / "dist" / "BodyFaceRig-1.0.mzp"
out.parent.mkdir(exist_ok=True)
with ZipFile(out.with_suffix(".tmp"), "w", ZIP_DEFLATED) as archive:
    for path in sorted((ROOT / "package").iterdir()):
        archive.write(path, path.name)
    for path in sorted((ROOT / "src").rglob("*")):
        if path.is_file():
            archive.write(path, "BodyFaceRig/" + path.relative_to(ROOT / "src").as_posix())
out.with_suffix(".tmp").replace(out)
print(out)
