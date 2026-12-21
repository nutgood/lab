"""Fill /nuggets/immich-pr/test-images with ~10GB of photos for immich-pr instances.

- immich-test-assets/: immich's own test assets (odd formats, RAW, HEIC,
  videos, metadata edge cases), about 400MB.
- unsplash/: photos from the Unsplash Lite dataset, in dataset order, until the
  whole directory holds TARGET_BYTES. Each file's mtime is the photo's
  submission date, so the timeline isn't one single day.

Safe to rerun: what's already there is kept and counted. Writes .complete when
done; instances wait for it before uploading.
"""

import csv
import io
import os
import shutil
import sys
import tarfile
import urllib.request
import zipfile
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime

DEST = os.environ.get("DEST", "/nuggets/immich-pr/test-images")
TARGET_BYTES = int(os.environ.get("TARGET_BYTES", 10 * 1024**3))
TEST_ASSETS = "https://codeload.github.com/immich-app/test-assets/tar.gz/refs/heads/main"
UNSPLASH = "https://unsplash-datasets.s3.amazonaws.com/lite/latest/unsplash-research-dataset-lite-latest.zip"
UA = {"User-Agent": "immich-pr-test-images/1"}
TMP = os.environ.get("TMPDIR", "/tmp")


def get(url, timeout=120):
    return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=timeout)


def download(url, path):
    part = path + ".part"
    with get(url) as r, open(part, "wb") as f:
        shutil.copyfileobj(r, f, 1 << 20)
    os.replace(part, path)


def du(path):
    total = 0
    for root, _, files in os.walk(path):
        for name in files:
            if not name.endswith(".part"):
                total += os.path.getsize(os.path.join(root, name))
    return total


def test_assets():
    out = os.path.join(DEST, "immich-test-assets")
    if os.path.exists(out):
        return
    print("downloading immich test-assets", flush=True)
    archive = os.path.join(TMP, "test-assets.tar.gz")
    download(TEST_ASSETS, archive)
    staging = out + ".part"
    shutil.rmtree(staging, ignore_errors=True)
    with tarfile.open(archive) as tar:
        tar.extractall(staging, filter="data")
    # the archive has one top-level directory, test-assets-main/
    (top,) = os.listdir(staging)
    os.rename(os.path.join(staging, top), out)
    os.rmdir(staging)
    os.remove(archive)


def unsplash():
    out = os.path.join(DEST, "unsplash")
    os.makedirs(out, exist_ok=True)
    print("downloading the unsplash lite dataset index", flush=True)
    archive = os.path.join(TMP, "unsplash-lite.zip")
    download(UNSPLASH, archive)
    with zipfile.ZipFile(archive) as z, z.open("photos.tsv000") as f:
        rows = list(csv.DictReader(io.TextIOWrapper(f, "utf-8"), delimiter="\t", quoting=csv.QUOTE_NONE))
    os.remove(archive)

    total = du(DEST)
    print(f"{total / 1024**3:.1f} GiB present, target {TARGET_BYTES / 1024**3:.1f} GiB", flush=True)

    def fetch(row):
        path = os.path.join(out, row["photo_id"] + ".jpg")
        if os.path.exists(path):
            return 0
        try:
            download(row["photo_image_url"], path)
        except Exception as e:  # a missing photo isn't worth failing for
            print(f"skip {row['photo_id']}: {e}", file=sys.stderr, flush=True)
            return 0
        try:
            ts = datetime.fromisoformat(row["photo_submitted_at"].replace(" ", "T")).timestamp()
            os.utime(path, (ts, ts))
        except ValueError:
            pass
        return os.path.getsize(path)

    rows = [r for r in rows if not os.path.exists(os.path.join(out, r["photo_id"] + ".jpg"))]
    with ThreadPoolExecutor(8) as pool:
        for i in range(0, len(rows), 64):
            if total >= TARGET_BYTES:
                break
            total += sum(pool.map(fetch, rows[i : i + 64]))
            print(f"{total / 1024**3:.2f} GiB", flush=True)


def main():
    os.makedirs(DEST, exist_ok=True)
    for d in (os.path.dirname(DEST), DEST):
        os.chmod(d, 0o2770)
    test_assets()
    unsplash()
    open(os.path.join(DEST, ".complete"), "w").close()
    print("done", flush=True)


main()
