#!/bin/zsh
set -eu
cd "${0:A:h}"
if [[ -e Roman-30.mov ]]; then
  echo "Roman-30.mov already exists. Move it before rendering another version."
  exit 1
fi
mkdir -p tiles/{16,17} source
if [[ ! -s source/Roman-25.jpeg ]]; then
  curl -fLsS --retry 3 'https://assets.science.nasa.gov/content/dam/science/missions/rst/releases/2026/12/STScI-01M91239P2E7R443PXVB8R7Y3H.jpg/jcr:content/renditions/25-Cropped.jpeg' -o source/Roman-25.jpeg.part
  mv source/Roman-25.jpeg.part source/Roman-25.jpeg
fi
python3 fetch.py
work="Roman-30-$$.part.mov"
caffeinate -i swift -suppress-warnings Render.swift 1800 "$work"
mv "$work" Roman-30.mov
echo "Finished $PWD/Roman-30.mov"
