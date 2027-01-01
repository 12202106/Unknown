"""Reject transient layout jumps as well as differing final canvas positions."""
import sys
from pathlib import Path

events = [
    line.split("TabTrace ", 1)[1].strip()
    for line in Path(sys.argv[1]).read_text().splitlines()
    if "TabTrace " in line
]
start, end = events.index("start"), events.index("end")
frames = [event for event in events[:start] if event.startswith("canvas ")]
if not frames:
    raise SystemExit("No canvas was laid out before the switch")
print("Initial", frames[-1])
expected = ["selected " + name for name in ("滤镜", "裁剪", "工具", "调整")]
actual = events[start + 1:end]
if actual != expected:
    raise SystemExit(f"Unexpected tab or canvas change during switching: {actual}")
print("Continuous canvas across all four tabs")
