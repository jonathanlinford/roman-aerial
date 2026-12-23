#!/bin/zsh
set -eu
cd "${0:A:h}"
if [[ ! -s Renderer/Roman-30.mov ]]; then
  echo "Render or download Renderer/Roman-30.mov first."
  exit 1
fi
(
  cd Renderer
  swift -suppress-warnings Frames.swift Roman-30.mov
)
python3 Wallpaper.py install
