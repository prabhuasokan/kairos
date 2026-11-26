# Kairos — App Store listing (v1.0)

Everything to paste into App Store Connect. Character limits are Apple's.

## App information

| Field | Value |
|---|---|
| Name (30) | Kairos: The Opportune Moment |
| Subtitle (30) | Weather you feel |
| Bundle ID | com.prabhuasokan.kairos |
| SKU | kairos-ios-1 |
| Primary language | English (U.S.) |
| Primary category | Weather |
| Secondary category | Lifestyle |
| Price | Free |
| Age rating | 4+ (answer "None" / "No" to every question) |
| Copyright | 2026 Prabhu Asokan |

## Promotional text (170)

Not what time it is. What it's time for. Kairos tells you how the day feels, in words, over paintings of where you are.

## Description

Kairos is a context-aware companion for everyday life, beginning with weather.

Most weather apps hand you a grid of numbers and leave the rest to you. Kairos tells you what it's actually like outside, in words: Sticky and rainy. Crisp. Warm. Blustery. One feeling, worked out from the air temperature, sun, wind and humidity together.

WORDS FIRST
Open the app and read the day: "Light jacket weather." "Hardly any wind." "No umbrella needed." Flip the card when you want the numbers behind the words.

A DAY ON A DIAL
Turn the ring to move through the next 24 hours. The words, the feel and the painting change with the hour, from morning light to a clear night.

PAINTED PLACES
Every scene is a painting of where you are, in its season, weather and time of day. Rain runs down the glass. Wipe the fog away with your finger.

WHY IT'S LIKE THIS
Tap Why to read what the official forecasters are saying about your area, retold in everyday language on your iPhone by Apple Intelligence. Their original notes are always there underneath.

QUIET BY DESIGN
No ads. No accounts. No tracking. Your location is used only to fetch your forecast.

Weather data from Apple Weather. Forecaster notes from the U.S. National Weather Service and, for Chennai, the India Meteorological Department; Why is available in the United States and in Chennai. The plain-words retelling needs an iPhone with Apple Intelligence turned on; other iPhones show the forecasters' own summary.

## Keywords (100)

weather,forecast,feels like,rain,temperature,humidity,wind,minimal,painting,NWS,sky,sunrise,calm

## URLs

- Support URL: https://prabhuasokan.github.io/kairos-site/
- Privacy Policy URL: https://prabhuasokan.github.io/kairos-site/privacy.html
- Marketing URL: optional, leave blank

## What's New

### 1.3.1

The sea, from the real coast.

- The sea card now shows the nearest beach that faces the open ocean, not the nearest river or harbour. From Manhattan that's Point Lookout on Long Island; from San Francisco, Ocean Beach.
- The tide, the king tides and the coastal warnings all come from that beach, and the card says how far away it is.

### 1.3

The moon and the sea.

- Tap the moon at the top to see tonight's moon, drawn from NASA's maps of its surface: its phase, and when it rises and sets.
- Turn the dial to see the moon on any day ahead, and when the next full and new moons come.
- By the sea, Kairos tells you what the ocean is doing, in one word from Still to Thundering: how big the swell is and how often it comes, the tide, and the year's highest king tides.
- A live picture of the sea under tonight's moon, with the sound of the waves if you want it.
- The ? screen now explains the moon and the sea, in sections you can open and close.

Tides and swell come from NOAA and the National Weather Service, so the sea is for US coasts for now.

### 1.2.1

Small fixes to the rain on your lock screen.

- The Dynamic Island and lock screen no longer show a time that has already passed. Once the rain stops, they say so.
- Opening Kairos brings the lock-screen card up to date, or clears it when the rain has gone.
- The hour, minute by minute, keeps time while it's open.
- If your phone is slow to find you, Kairos uses where you were last instead of another city.

### 1.2

Rain, minute by minute.

When rain is on the way, Kairos now says what it's doing and when it changes: "Pouring until 5:12. Then drizzle, dry by 5:20." Tap it to see the next hour minute by minute, and drag along it to read any moment.

Put it on your lock screen: rain on glass in the colour of the rain, the next three hours at a glance, and a tap to see what it'll be like in 30 minutes.

Ask to be told when the rain eases or stops, and Kairos will let you know, even if the app is closed.

New on the ? page: what a millimetre of rain an hour actually feels like.

### 1.0

The first version of Kairos.

## App Privacy ("nutrition label")

Answer: **Data Not Collected.**
Reasoning: the app has no accounts, analytics or ads. Your approximate location is sent to Apple
Weather and the National Weather Service only to answer the forecast request in real time, which
Apple's definition does not count as collection.

## Export compliance

Already answered in the build (`ITSAppUsesNonExemptEncryption = NO`): the app only uses the
encryption built into iOS (HTTPS).

## Notes for App Review

Kairos needs no account or sign-in.

- Weather comes from WeatherKit. The Apple Weather mark and the legal link are at the bottom of the main screen.
- The "Why" button fetches the public Area Forecast Discussion from the U.S. National Weather Service (api.weather.gov) for the current place and retells it with the on-device Foundation Models framework. Outside the United States, or on a device without Apple Intelligence, the card says so or shows the forecasters' own summary instead.
- If location access is declined, the app still works: pick a place from the menu at the top left.
- The fog on rainy or humid scenes can be wiped away with a finger.
- Rain, minute by minute (1.2): when Apple Weather's minute forecast shows rain in the next hour, a strip appears at the bottom of the main screen. Tap it for the hour, minute by minute. "Show on lock screen" starts a Live Activity; its buttons (Now, In 30 min, and a reminder for when the rain eases or stops) work from the lock screen. The reminder is a local notification and asks for notification permission the first time. If it isn't raining where you test, the strip does not appear; Apple's minute forecast is available in the United States and some other countries.

## Screenshots (1206 x 2622, in `screenshots/upload/`, numbered in upload order)

In `screenshots/`, in upload order:

1. `01_nyc_rain.png` — Sticky and rainy, Manhattan
2. `02_sd_clear.png` — Warm, San Diego
3. `05_nyc_evening.png` — the dial turned to 6 pm
4. `04_why.png` — the Why card
5. `06_nyc_numbers.png` — the numbers side of the card
6. `03_sd_night.png` — San Diego at 9 pm
