from pathlib import Path


def write_executable(directory: Path, name: str, contents: str) -> None:
    path = directory / name
    path.write_text(contents)
    path.chmod(0o755)
