#!/bin/zsh
# Run the felt-weather word engine over a real year for every region and build the review page.
#   tools/words/run.sh            (fetches the year once, then reuses it)
set -e
cd "${0:A:h}/../.."
W=tools/words

[[ -f $W/data/manhattan.json ]] || python3 -I $W/fetch_history.py

xcrun swiftc -O -o $W/out/words \
  Feel/Weather/Forecast.swift Feel/Feel/FeelModel.swift Feel/Feel/SolarPosition.swift \
  Feel/Words/FeltLexicon.swift Feel/Words/FeltWeather.swift Feel/Words/FeltPlainTalk.swift $W/main.swift

for f in $W/data/*.json; do
  $W/out/words $f $W/out/$(basename $f)
done

python3 -I $W/build_review.py
