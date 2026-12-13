"""Builds door-sign-article-medium.md (for pasting into Medium) from the draft.

    python3 docs/article/make_medium.py

- drops HTML comments; `<!-- image: path | caption: ... -->` becomes an
  `[IMAGE path | caption: ...]` marker to upload by hand;
- removes blank lines inside code blocks: Medium ends a code block at a blank
  line when Markdown is pasted;
- turns the cheat sheet table into a list.
"""

import re
from pathlib import Path

here = Path(__file__).parent
text = (here / "door-sign-article-draft.md").read_text()

text = re.sub(
    r"<!--\s*image:\s*(.*?)\s*-->",
    lambda m: f"[IMAGE {' '.join(m.group(1).split())}]",
    text,
    flags=re.S,
)
text = re.sub(r"<!--.*?-->\n?", "", text, flags=re.S)

out = []
in_code = False
for line in text.splitlines():
    if line.startswith("```"):
        in_code = not in_code
    elif in_code and not line.strip():
        continue
    elif not in_code and line.startswith("|"):
        cells = [c.strip() for c in line.strip("|").split("|")]
        if cells[0] in ("Symptom", "---"):
            continue
        symptom, cause, fix = cells
        out.append(f"- **{symptom}.** Cause: {cause}. Fix: {fix}.")
        continue
    out.append(line)

result = re.sub(r"\n{3,}", "\n\n", "\n".join(out)).strip() + "\n"
(here / "door-sign-article-medium.md").write_text(result)
