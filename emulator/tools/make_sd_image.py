"""Pack a flat 8.3 directory or the local board fixtures into an SD image."""
import argparse
from contextlib import closing
import os
from pathlib import Path
from tempfile import NamedTemporaryFile

from ..devices.sd import board_card, open_card


def build(source, output, force=False):
    output = Path(output).absolute()
    if source is not None:
        source = Path(source).resolve()
        if not source.is_dir() or output.resolve().is_relative_to(source):
            raise ValueError("choose an input folder and an output outside it")
    if force and output.suffix.lower() != ".img":
        raise ValueError("--force requires an .img output")
    if output.exists() and not force:
        raise FileExistsError(f"{output} exists, use --force to replace")
    with closing(board_card() if source is None else open_card(source)) as card:
        output.parent.mkdir(parents=True, exist_ok=True)
        tmp = None
        try:
            with NamedTemporaryFile(dir=output.parent, delete=False) as f:
                tmp = Path(f.name)
                f.write(card.header)
                for start, data in zip(card.starts, card.maps):
                    f.seek(card.data + start)
                    for offset in range(0, len(data), 1024*1024):
                        f.write(data[offset:offset+1024*1024])
                f.truncate(len(card))
                f.flush()
                os.fsync(f.fileno())
            if force:
                tmp.replace(output)
            elif os.name == "nt":
                tmp.rename(output)
            else:
                os.link(tmp, output)
            return len(card.names), len(card)
        finally:
            if tmp is not None:
                tmp.unlink(missing_ok=True)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    inputs = parser.add_mutually_exclusive_group(required=True)
    inputs.add_argument("--board", action="store_true", help="pack the five local TF fixtures")
    inputs.add_argument("--source", type=Path, help="folder of ASCII 8.3 files")
    parser.add_argument("-o", "--output", type=Path, required=True)
    parser.add_argument("--force", action="store_true", help="replace an existing image")
    args = parser.parse_args(argv)
    try:
        files, size = build(args.source, args.output, args.force)
    except (OSError, ValueError) as exc:
        parser.error(str(exc))
    print(f"{args.output} ({files} files, {size} bytes)")
    print(f'python -m emulator --gui --sd "{args.output}"')


if __name__ == "__main__":
    main()
