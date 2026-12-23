#!/bin/sh
# Builds the practice page (you against bots, no server) into practice/site.
# Needs js_of_ocaml: opam install js_of_ocaml js_of_ocaml-ppx
set -e
cd "$(dirname "$0")/.."
dune build --profile release ./practice/engine.bc.js
site=practice/site
mkdir -p $site
cp web/static/*.* $site/
cp assets/*.png practice/local.js $site/
cp -f _build/default/practice/engine.bc.js $site/engine.js
chmod u+w $site/engine.js
# all the drawings in one file, so the page loads in one go
python3 - "$site" <<'PY'
import base64, json, pathlib, sys
art = {f.stem: "data:image/svg+xml;base64," + base64.b64encode(f.read_bytes()).decode()
       for f in sorted(pathlib.Path("web/static/art").glob("*.svg"))}
pathlib.Path(sys.argv[1], "art.js").write_text("window.ART = " + json.dumps(art, indent=0) + ";\n")
PY
sed -e 's#<title>.*</title>#<title>Super Complicated Card Game</title>\
  <meta name="claude:search" content="A playable card game table where every card has a different power. You play against one to five computer opponents, attacking, blocking, healing and stealing until one player is left. Hand-drawn style cards in muted colours on a wooden table; similar to Bang or Uno with special cards.">#' \
  -e 's#<script src="cards.js">#<script src="art.js"></script>\
  <script src="engine.js"></script>\
  <script src="local.js"></script>\
  <script src="cards.js">#' web/static/index.html > $site/index.html
echo "Built $site"
