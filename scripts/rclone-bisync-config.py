#!/usr/bin/env python3

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile


DEFAULT_LOCAL_PATH = "~/OneDrive"


def run(command):
    try:
        result = subprocess.run(command, check=True, capture_output=True, text=True)
    except FileNotFoundError as error:
        raise RuntimeError(f"required command not found: {command[0]}") from error
    except subprocess.CalledProcessError as error:
        detail = (error.stderr or "").strip()
        raise RuntimeError(detail or f"{command[0]} exited with status {error.returncode}") from error
    return result.stdout.strip()


def config_file():
    config_home = os.environ.get("XDG_CONFIG_HOME") or str(Path.home() / ".config")
    return Path(config_home) / "rclone.activity" / "bisync.json"


def configured_remotes():
    remotes = [remote for remote in run(["rclone", "listremotes"]).splitlines() if remote]
    if len(remotes) > 100 or any(len(remote) > 256 for remote in remotes):
        raise ValueError("rclone returned too many or oversized remote names")
    return remotes


def remote_options(remotes):
    return [
        {"id": remote, "name": remote.replace("<", "‹").replace(">", "›")}
        for remote in remotes
    ]


def validate_local_path(value):
    if not isinstance(value, str) or not value or len(value) > 4096:
        raise ValueError("local path must be between 1 and 4096 characters")
    if "\n" in value or "\r" in value or "\0" in value:
        raise ValueError("local path must be a single path")
    if not (value.startswith("~/") or value.startswith("/")):
        raise ValueError("local path must start with ~/ or /")
    if value in ("~/", "/"):
        raise ValueError("local path cannot be a filesystem root")
    return value


def load_config():
    remotes = configured_remotes()
    path = config_file()
    values = {}
    if path.exists():
        try:
            values = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as error:
            raise ValueError(f"cannot read {path}: {error}") from error
        if not isinstance(values, dict):
            raise ValueError(f"invalid configuration in {path}")

    saved_remote = values.get("remote", "")
    if saved_remote and saved_remote not in remotes:
        raise ValueError(f"saved remote is not configured: {saved_remote}")
    remote = saved_remote or ("onedrive:" if "onedrive:" in remotes else (remotes[0] if remotes else ""))
    local_path = validate_local_path(values.get("localPath", DEFAULT_LOCAL_PATH))
    print(json.dumps(
        {"remote": remote, "localPath": local_path, "remotes": remote_options(remotes)},
        ensure_ascii=False,
    ))


def save_config(remote, local_path):
    remotes = configured_remotes()
    if remote not in remotes:
        raise ValueError(f"remote is not configured: {remote}")
    local_path = validate_local_path(local_path)

    path = config_file()
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    descriptor, temporary_path = tempfile.mkstemp(prefix=".bisync-", dir=path.parent, text=True)
    try:
        with os.fdopen(descriptor, "w", encoding="utf-8") as settings_file:
            json.dump(
                {"version": 1, "remote": remote, "localPath": local_path},
                settings_file,
                ensure_ascii=False,
                indent=2,
            )
            settings_file.write("\n")
        os.chmod(temporary_path, 0o600)
        os.replace(temporary_path, path)
    finally:
        if os.path.exists(temporary_path):
            os.unlink(temporary_path)
    print("Configuración guardada; la sincronización sigue pausada.")


def main(arguments):
    if arguments == ["load"]:
        load_config()
        return
    if len(arguments) == 3 and arguments[0] == "save":
        save_config(arguments[1], arguments[2])
        return
    raise ValueError("usage: rclone-bisync-config.py load | save REMOTE LOCAL_PATH")


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except (OSError, RuntimeError, ValueError) as error:
        print(f"rclone bisync settings: {error}", file=sys.stderr)
        raise SystemExit(1) from error
