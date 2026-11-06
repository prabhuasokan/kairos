#!/bin/zsh
# Generate Feel scene paintings. Asks for your OpenAI key (hidden). It is never written anywhere.
#
#   art/paint.sh autumn winter            every missing autumn + winter scene, all cities
#   art/paint.sh sandiego_winter          one city, one season
#   art/paint.sh --force nyc_autumn_dawn_fog   redo one you didn't like
#   art/paint.sh --limit 3 bayarea        just a few to try
#
# Any generate option works: --city, --workers, --quality, --limit, --force.
cd "${0:A:h}/.."

if (( $# == 0 )); then
  sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'
  exit 1
fi

while [[ "$OPENAI_API_KEY" != sk-* ]]; do
  [[ -n "$OPENAI_API_KEY" ]] && print "That doesn't look like a key (keys start with sk-). Copy it again and retry."
  print -n "Paste your OpenAI API key (hidden, not saved), then press Return: "
  read -rs OPENAI_API_KEY
  print
done
export OPENAI_API_KEY

python3 -I art/generate_scenes.py generate "$@" \
  && python3 -I art/generate_scenes.py sheet >/dev/null \
  && print "\nContact sheet: art/contact-sheet.html. Tell Claude when you've looked."
