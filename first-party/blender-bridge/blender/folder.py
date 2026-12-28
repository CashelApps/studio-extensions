# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.blender-bridge.txt.
"""Local command for GLBs on disk. Never accepts a Studio job or a script."""

import os
import shutil
import sys
import tempfile
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import cashel_job as job  # noqa: E402
import cashel_models as models  # noqa: E402


def main():
    job.require("CASHEL_BRIDGE_JOB" not in os.environ and "--" in sys.argv)
    args = sys.argv[sys.argv.index("--") + 1:]
    job.require(len(args) == 2 and args[0] in models.JOBS, "Pass a built-in model job and a folder.")
    source = Path(args[1])
    job.require(source.is_absolute() and source.is_dir(), "Give the folder's absolute path.")
    job.checked(str(source))
    files = []
    for path in source.iterdir():
        if path.suffix.casefold() == ".glb":
            job.require(len(files) < 128, "Split the folder into groups of up to 128 models.")
            files.append(path)
    files.sort()
    job.require(files, "No GLB models in this folder.")
    job.require(len({p.name.casefold() for p in files}) == len(files),
                "Use distinct filenames, even ignoring case.")
    for path in files:
        job.require(path.is_file() and not path.is_symlink() and path.stat().st_nlink == 1,
                    "Use regular GLB files without links.")
        job.check_glb(str(path))
    folder = tempfile.mkdtemp(prefix="converted-", dir=source)
    print("New copies in", folder, flush=True)
    for path in files:
        entry = {"file": str(path), "back": path.name}
        result = models.process(folder, entry, models.JOBS[args[0]], {})
        target = Path(folder, path.name)
        if not target.exists():
            with path.open("rb") as original, target.open("xb") as copy:
                shutil.copyfileobj(original, copy)
        print(path.name, result)


if __name__ == "__main__":
    main()
