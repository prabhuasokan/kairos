# Kairos

**Weather you feel.** An iPhone weather app that tells you what it's like outside in words, over
paintings of where you are.

[Download on the App Store](https://apps.apple.com/app/id6833256539) ·
[Support](https://prabhuasokan.github.io/kairos-site/) ·
[Privacy](https://prabhuasokan.github.io/kairos-site/privacy.html)

![Four screens of Kairos: a rainy Manhattan, a warm San Diego, a cool evening, and the Why card](docs/readme/screens.jpg)

Kairos (καιρός) is Greek for the right moment, and the modern Greek word for weather.

## What it does

- **Words first.** "Sticky and rainy." "Light jacket weather." "No umbrella needed." One feel
  number, worked out from air temperature, sun, wind and humidity together. Flip the card for the
  numbers behind the words.
- **A day on a dial.** Turn the ring to move through the next 24 hours. The words, the feel and the
  painting change with the hour.
- **Painted places.** Every scene is a painting of the place in its season, weather and time of day.
  Rain runs down the glass, and fog wipes away under your finger.
- **Why it's like this.** The official forecasters' notes for your area, retold in everyday language
  on the phone by Apple Intelligence, with their own words underneath.
- **Rain, minute by minute.** When rain is coming: what it's doing and when it changes, in the app
  and as a Live Activity on the lock screen.
- **The moon and the sea.** Tonight's moon drawn from NASA's maps, and on US coasts the swell, the
  tide and the year's king tides, with a live sea scene and its sound.

No ads, no accounts, no tracking. Location is used only to fetch the forecast.

## Where the paintings are

Manhattan, Brooklyn, San Francisco, the Bay Area, La Jolla, San Diego, Phoenix and Chennai, in
autumn and winter so far. Anywhere else gets a general set.

## What's in this repository

| Folder | What it holds |
|---|---|
| `Feel/` | The app, in SwiftUI and Metal. `Feel/Feel/` is the feel model, `Weather/` the forecast sources, `Words/` the wording, `Moon/` the moon and the sea, `Scenes/` the paintings, `Shaders/` the rain and fog on the glass. |
| `KairosLive/` | The lock-screen Live Activity for rain. |
| `Shared/` | Code used by both the app and the Live Activity. |
| `art/` | How the paintings are made: one description per place in `art/cities/`, a shared style, and the script that generates them. |
| `tools/` | Checks on the wording against past weather. |
| `docs/features/` | Write-ups of features, built and planned. |
| `marketing/` | App Store text and the scripts behind the teasers and posters. |

The Xcode project and target are still called "Feel", the app's working name.

## Building it yourself

You need a Mac with a recent Xcode (the iOS 26 SDK or later) and a paid Apple Developer account,
because the forecast comes from WeatherKit.

1. Open `Feel.xcodeproj`.
2. In both targets, set your own team and change the bundle identifiers from
   `com.prabhuasokan.kairos` to ones of your own.
3. Turn on the WeatherKit capability for your app identifier in the Apple Developer portal.
4. Run on an iPhone or a simulator with iOS 26 or later.

Some things depend on where and what you run it on:

- **Why** covers the United States and Chennai. The plain-words retelling needs an iPhone with
  Apple Intelligence turned on; other iPhones show the forecasters' own summary.
- **Rain, minute by minute** appears only when Apple's minute forecast shows rain in the next hour,
  and that forecast exists in the United States and some other countries.
- **The sea** uses NOAA and National Weather Service data, so it is for US coasts.

Making new paintings with `art/paint.sh` needs your own OpenAI key and costs money per image. The
script asks for the key each time and does not store it.

## Licence

The source code is under the [MIT licence](LICENSE). The Kairos name, the icon, the paintings, the
sounds and the marketing material are not; see [NOTICE.md](NOTICE.md).

Weather data from Apple Weather. Forecaster notes from the U.S. National Weather Service and the
India Meteorological Department. Tides and swell from NOAA.
