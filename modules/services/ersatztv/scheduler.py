import argparse
import json
import os
import random
import re
import subprocess
import tempfile
import uuid
import xml.etree.ElementTree as ET
from datetime import datetime, timedelta, timezone
from pathlib import Path

PLAYOUT_VERSION = "https://ersatztv.org/playout/version/0.0.7"
VIDEO_EXTENSIONS = {".avi", ".m4v", ".mkv", ".mov", ".mp4", ".ts", ".webm"}
EPISODE = re.compile(r" - S(\d+)E(\d+)(?:-?E\d+)*(?: - (.+?))?(?: \[.*)?$")
SHOW_SUFFIX = re.compile(r"(?: \(\d{4}\))?(?: \[[^\]]*\])*$")
IMAGE_EXTENSIONS = (".jpg", ".png", ".webp")


def parse_args():
    parser = argparse.ArgumentParser()
    parser.add_argument("--shows", type=Path, required=True)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--playout", type=Path, required=True)
    parser.add_argument("--xmltv", type=Path, required=True)
    parser.add_argument("--channel", required=True)
    parser.add_argument("--cache", type=Path, required=True)
    parser.add_argument("--ffprobe", default="ffprobe")
    parser.add_argument("--audio-language", action="append", default=[])
    parser.add_argument("--rebuild", action="store_true")
    parser.add_argument("--build-under", type=float, default=36)
    parser.add_argument("--build-to", type=float, default=48)
    parser.add_argument("--retain", type=float, default=24)
    return parser.parse_args()


def write_atomic(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix=".tmp-")
    with os.fdopen(fd, "wb") as f:
        f.write(data)
    os.chmod(tmp, 0o640)
    os.replace(tmp, path)


def epoch_ms(dt):
    return int(dt.timestamp() * 1000)


def from_ms(ms):
    return datetime.fromtimestamp(ms / 1000, timezone.utc)


def playout_files(folder):
    for path in folder.glob("*.json"):
        try:
            start, finish = (from_ms(int(p)) for p in path.stem.split("_"))
        except ValueError:
            continue
        yield path, start, finish


def find_image(folder, names):
    for name in names:
        for ext in IMAGE_EXTENSIONS:
            path = folder / f"{name}{ext}"
            if path.is_file():
                return str(path)
    return None


def scan(root, folders):
    shows = {}
    for folder in folders:
        name = SHOW_SUFFIX.sub("", folder)
        poster = find_image(root / folder, ["poster", "folder"])
        backdrop = find_image(root / folder, ["backdrop", "fanart"])
        episodes = []
        for path in sorted((root / folder).rglob("*")):
            if path.suffix.lower() not in VIDEO_EXTENSIONS:
                continue
            match = EPISODE.search(path.stem)
            if not match or int(match[1]) == 0:
                continue
            episodes.append(
                {
                    "show": name,
                    "path": str(path),
                    "season": int(match[1]),
                    "episode": int(match[2]),
                    "title": match[3],
                    "poster": poster,
                    "backdrop": backdrop,
                    "still": find_image(path.parent, [f"{path.stem}-thumb"]),
                }
            )
        if episodes:
            shows[name] = episodes
        else:
            print(f"no episodes found in {folder}")
    return shows


def probe(ffprobe, path, languages):
    result = subprocess.run(
        [ffprobe, "-v", "error", "-of", "json", "-show_entries",
         "format=duration:stream=index,codec_type:stream_tags=language", path],
        capture_output=True, text=True,
    )
    try:
        info = json.loads(result.stdout)
        seconds = float(info["format"]["duration"])
    except (json.JSONDecodeError, KeyError, ValueError):
        print(f"cannot probe {path}: {result.stderr.strip()}")
        return None
    tracks = {}
    for stream in info.get("streams", []):
        if stream.get("codec_type") == "audio":
            language = stream.get("tags", {}).get("language")
            tracks.setdefault(language, stream["index"])
    audio = next((tracks[lang] for lang in languages if lang in tracks), None)
    return {"seconds": seconds, "audio": audio}


def probe_all(shows, cache_path, ffprobe, languages):
    try:
        cache = json.loads(cache_path.read_text())
    except (FileNotFoundError, json.JSONDecodeError):
        cache = {}
    fresh = {}
    for episodes in shows.values():
        for ep in episodes:
            stat = os.stat(ep["path"])
            key = f"{stat.st_size}:{stat.st_mtime_ns}:{','.join(languages)}"
            cached = cache.get(ep["path"])
            if cached and cached["key"] == key:
                fresh[ep["path"]] = cached
                continue
            result = probe(ffprobe, ep["path"], languages)
            if result:
                fresh[ep["path"]] = {"key": key, **result}
    write_atomic(cache_path, json.dumps(fresh).encode())
    for name in list(shows):
        shows[name] = [ep for ep in shows[name] if ep["path"] in fresh]
        for ep in shows[name]:
            ep["seconds"] = fresh[ep["path"]]["seconds"]
            ep["audio"] = fresh[ep["path"]]["audio"]
        if not shows[name]:
            del shows[name]
    return shows


def schedule(shows, start, until, rng):
    decks = {}
    last = None
    items = []
    current = start
    while current < until:
        names = [n for n in shows if n != last] or list(shows)
        name = rng.choices(names, [len(shows[n]) for n in names])[0]
        if not decks.get(name):
            decks[name] = rng.sample(shows[name], len(shows[name]))
        ep = decks[name].pop()
        finish = current + timedelta(seconds=ep["seconds"])
        items.append((current, finish, ep))
        current = finish
        last = name
    return items


def playout_item(start, finish, ep):
    item = {
        "id": str(uuid.uuid4()),
        "start": start.isoformat(timespec="milliseconds"),
        "finish": finish.isoformat(timespec="milliseconds"),
        "source": {"source_type": "local", "path": ep["path"]},
    }
    if ep["audio"] is not None:
        item["tracks"] = {"audio": {"stream_index": ep["audio"]}}
    return item


def write_playout(folder, items):
    start, finish = items[0][0], items[-1][1]
    doc = {
        "version": PLAYOUT_VERSION,
        "items": [playout_item(s, f, ep) for s, f, ep in items],
    }
    path = folder / f"{epoch_ms(start)}_{epoch_ms(finish)}.json"
    write_atomic(path, json.dumps(doc, indent=2).encode())


def xmltv_time(dt):
    return dt.strftime("%Y%m%d%H%M%S %z")


def parse_xmltv_time(value):
    return datetime.strptime(value, "%Y%m%d%H%M%S %z")


def write_xmltv(path, channel, items, retain_after, keep_old):
    tv = ET.Element("tv")
    first = items[0][0] if items else None
    try:
        old_programmes = ET.parse(path).getroot().iter("programme")
    except (FileNotFoundError, ET.ParseError):
        old_programmes = []
    for old in old_programmes if keep_old else []:
        stop = parse_xmltv_time(old.get("stop"))
        start = parse_xmltv_time(old.get("start"))
        if stop > retain_after and (first is None or start < first):
            tv.append(old)
    for start, finish, ep in items:
        programme = ET.SubElement(
            tv, "programme",
            channel=channel, start=xmltv_time(start), stop=xmltv_time(finish),
        )
        ET.SubElement(programme, "title").text = ep["show"]
        if ep["title"]:
            ET.SubElement(programme, "sub-title").text = ep["title"]
        if ep.get("poster"):
            ET.SubElement(programme, "icon", src=ep["poster"])
        ET.SubElement(programme, "episode-num", system="xmltv_ns").text = (
            f"{ep['season'] - 1}.{ep['episode'] - 1}."
        )
        ET.SubElement(programme, "episode-num", system="onscreen").text = (
            f"S{ep['season']:02}E{ep['episode']:02}"
        )
        for kind in ("still", "backdrop"):
            if ep.get(kind):
                ET.SubElement(programme, "image", type=kind).text = ep[kind]
    write_atomic(path, ET.tostring(tv, encoding="utf-8", xml_declaration=True))


def main():
    args = parse_args()
    now = datetime.now(timezone.utc).astimezone()
    retain_after = now - timedelta(hours=args.retain)
    args.playout.mkdir(parents=True, exist_ok=True)

    existing = list(playout_files(args.playout))
    horizon = None
    if not args.rebuild:
        horizon = max((f for _, _, f in existing), default=None)

    items = []
    if horizon is None or horizon < now + timedelta(hours=args.build_under):
        folders = [
            line.strip()
            for line in args.shows.read_text().splitlines()
            if line.strip()
        ]
        shows = probe_all(
            scan(args.root, folders), args.cache, args.ffprobe,
            args.audio_language,
        )
        if not shows:
            raise SystemExit("no playable episodes found")
        start = horizon.astimezone() if horizon and horizon > now else now
        until = now + timedelta(hours=args.build_to)
        items = schedule(shows, start, until, random.SystemRandom())
        write_playout(args.playout, items)
        print(f"scheduled {len(items)} episodes until {items[-1][1]}")

    write_xmltv(
        args.xmltv, args.channel, items, retain_after, not args.rebuild,
    )

    for path, _, finish in existing:
        if args.rebuild or finish < retain_after:
            path.unlink()


if __name__ == "__main__":
    main()
