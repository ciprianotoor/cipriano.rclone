#!/usr/bin/env python3

from collections import Counter
import json
import os
from pathlib import Path
import re
import subprocess
import sys


MIME_TYPES = {
    "doc": "application/msword",
    "docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
    "xls": "application/vnd.ms-excel",
    "xlsx": "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    "ppt": "application/vnd.ms-powerpoint",
    "pptx": "application/vnd.openxmlformats-officedocument.presentationml.presentation",
}
APP_ID = re.compile(r"[A-Za-z0-9_.+-]+\.desktop\Z")


def run(command):
    result = subprocess.run(command, check=True, capture_output=True, text=True)
    return result.stdout.strip()


def application_directories():
    data_home = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share"))
    data_dirs = os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":")
    return [data_home / "applications"] + [
        Path(directory) / "applications" for directory in data_dirs if directory
    ]


def application_name(app_id):
    locale_name = (
        os.environ.get("LC_ALL")
        or os.environ.get("LC_MESSAGES")
        or os.environ.get("LANG")
        or ""
    ).split(".", 1)[0].split("@", 1)[0]
    locale_candidates = [locale_name, locale_name.split("_", 1)[0]]
    localized_names = {}
    default_name = None

    for directory in application_directories():
        candidates = [directory / app_id]
        if not candidates[0].is_file():
            candidates.extend(directory.rglob(app_id))
        for desktop_file in candidates:
            if not desktop_file.is_file():
                continue
            in_desktop_entry = False
            localized_names = {}
            default_name = None
            try:
                lines = desktop_file.read_text(encoding="utf-8", errors="replace").splitlines()
            except OSError:
                continue
            for line in lines:
                if line.startswith("["):
                    in_desktop_entry = line == "[Desktop Entry]"
                    continue
                if not in_desktop_entry or "=" not in line:
                    continue
                key, value = line.split("=", 1)
                if key == "Name":
                    default_name = value
                elif key.startswith("Name[") and key.endswith("]"):
                    localized_names[key[5:-1]] = value
            for candidate_locale in locale_candidates:
                if localized_names.get(candidate_locale):
                    return safe_label(localized_names[candidate_locale])
            if default_name:
                return safe_label(default_name)

    return app_id.removesuffix(".desktop").replace("-", " ").replace("_", " ")


def safe_label(value):
    return value.replace("<", "‹").replace(">", "›")


def registered_applications(mime_type):
    output = run(["gio", "mime", mime_type])
    applications = [
        line.strip()
        for line in output.splitlines()
        if APP_ID.fullmatch(line.strip())
    ]
    counts = Counter(applications)
    recommended = []
    for line in output.splitlines():
        app_id = line.strip()
        if counts[app_id] > 1 and app_id not in recommended:
            recommended.append(app_id)
    return recommended


def list_handlers():
    handlers = []
    for extension, mime_type in MIME_TYPES.items():
        applications = registered_applications(mime_type)
        default_app = run(["xdg-mime", "query", "default", mime_type])
        if default_app and default_app not in applications:
            applications.insert(0, default_app)
        handlers.append(
            {
                "extension": extension,
                "mime": mime_type,
                "default": default_app,
                "apps": [
                    {"id": app_id, "name": application_name(app_id)}
                    for app_id in applications
                ],
            }
        )
    print(json.dumps({"types": handlers}, ensure_ascii=False))


def set_handler(extension, app_id):
    mime_type = MIME_TYPES[extension]
    if not APP_ID.fullmatch(app_id) or app_id not in registered_applications(mime_type):
        raise ValueError(f"{app_id} is not registered for {extension}")
    run(["xdg-mime", "default", app_id, mime_type])


def main(arguments):
    if arguments == ["list"]:
        list_handlers()
        return
    if len(arguments) == 3 and arguments[0] == "set":
        extension, app_id = arguments[1:]
        if extension not in MIME_TYPES:
            raise ValueError(f"unsupported extension: {extension}")
        set_handler(extension, app_id)
        return
    raise ValueError("usage: rclone-mime-apps.py list | set EXTENSION APP.desktop")


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except (OSError, subprocess.CalledProcessError, ValueError) as error:
        print(f"rclone MIME settings: {error}", file=sys.stderr)
        raise SystemExit(1) from error
