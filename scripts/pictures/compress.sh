#!/usr/bin/env bash
# Compress the pictures in <folder>/raw into <folder>/final, and join the
# frames of the animation.
set -euo pipefail

folder="$1"
raw="${folder}/raw"
final="${folder}/final"
mkdir -p "${final}"
shopt -s nullglob

for image in "${raw}"/*.png; do
  name="$(basename "${image}")"
  pngquant --quality 80-100 --speed 1 --strip --force --output "${final}/${name}" "${image}" || cp -f "${image}" "${final}/${name}"
  optipng -quiet -o2 "${final}/${name}"
done

if [[ -f "${raw}/frames/timeline.json" ]]; then
  scaled="$(mktemp -d)"
  ffmpeg -loglevel error -i "${raw}/frames/%04d.png" -vf scale=1280:-2:flags=lanczos "${scaled}/%04d.png"
  python3 - "${raw}/frames/timeline.json" "${scaled}" "${final}" <<'PY'
import json, subprocess, sys
from pathlib import Path

timeline = json.loads(Path(sys.argv[1]).read_text())
scaled, final = Path(sys.argv[2]), Path(sys.argv[3])
# ffmpeg numbers its output from 1.
frames = [(scaled / f"{index + 1:04d}.png", item["ms"]) for index, item in enumerate(timeline)]
for name, how in (("lossless", ["-lossless"]), ("lossy", ["-lossy", "-q", "82"])):
    command = ["img2webp", "-loop", "0", *how, "-m", "6"]
    for path, ms in frames:
        command += ["-d", str(ms), str(path)]
    subprocess.run([*command, "-o", str(final / f"animation-{name}.webp")], check=True)
listing = scaled / "frames.txt"
listing.write_text("".join(f"file '{path}'\nduration {ms / 1000}\n" for path, ms in frames) + f"file '{frames[-1][0]}'\n")
subprocess.run(
    ["ffmpeg", "-loglevel", "error", "-y", "-f", "concat", "-safe", "0", "-i", str(listing), "-fps_mode", "vfr", "-vf",
     "scale=1000:-2:flags=lanczos,split[a][b];[a]palettegen=max_colors=128:stats_mode=full[p];[b][p]paletteuse=dither=none:diff_mode=rectangle",
     "-loop", "0", str(final / "animation.gif")],
    check=True,
)
PY
fi
ls -l "${final}"
