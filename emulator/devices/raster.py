"""Optional native kernels. Compile locally once per source/platform version."""
import ctypes as ct
import hashlib
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys
import tempfile


def load():
    source = Path(__file__).with_suffix(".c")
    if os.getenv("Z80_PURE_PYTHON") or not source.exists():
        return None
    key = hashlib.sha256(source.read_bytes()).hexdigest()[:16]
    cache = source.parent / "__pycache__"
    target = cache / ("raster-" + platform.machine() + "-" + key + (".dll" if os.name == "nt" else ".so"))
    try:
        if not target.exists():
            cache.mkdir(exist_ok=True)
            with tempfile.TemporaryDirectory(dir=cache) as tmp:
                out = Path(tmp) / target.name
                if os.name == "nt":
                    root = Path(os.environ["ProgramFiles(x86)"]) / "Microsoft Visual Studio"
                    cl = shutil.which("cl") or next(root.glob("*/*/VC/Tools/MSVC/*/bin/Hostx64/x64/cl.exe"))
                    cmd = [cl, "/nologo", "/O2", "/GS-", "/LD", source, "/link",
                           "/NOENTRY", "/NODEFAULTLIB", "/OUT:" + str(out)]
                else:
                    cmd = ["cc", "-O3", "-shared", "-fPIC", source, "-o", out]
                subprocess.run(cmd, cwd=tmp, check=True, capture_output=True, timeout=30)
                out.replace(target)
        lib = ct.CDLL(str(target))
        for fn in (lib.triangle, lib.voxel):
            fn.argtypes = [ct.c_void_p]*3 + [ct.POINTER(ct.c_int)]
            fn.restype = None
        lib.blit.argtypes = [ct.c_void_p, ct.c_void_p, ct.POINTER(ct.c_int)]
        lib.blit.restype = None
        return lib
    except (StopIteration, KeyError, OSError, subprocess.SubprocessError) as exc:
        print("Using Python rasterizer:", exc, file=sys.stderr)
        return None


native = load()
Params = ct.c_int * 11


def buffer(data, size):
    return (ct.c_ubyte * size).from_buffer(data)
