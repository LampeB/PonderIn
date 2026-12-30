# V3 design

The visual target is the [pond charter](charte-etang.md), decided on
29 December 2026 and delivered in 13 PRs. The reference of what the app shows
today is
[V3 — Card trail](v3-card-trail.md). It describes what is
delivered, what is missing and the visual rules to keep.

The decisions per area (course, lessons, vocabulary, quiz, languages,
navigation) are in [map/](map/app-map.md). Every design decision must
update the matching note, then the charter or the V3 reference when it
affects them.

The only HTML prototype kept is
[the former V3 plateau preview](mockups/v3-home-plateau-preview.html). Production
surfaces, ripples and animations stay drawn in Flutter; do not
introduce a raster asset to simulate them. The app
icon is an export of [ponderin-icon.svg](brand/ponderin-icon.svg), the lily pad
of the [logo](brand/ponderin-logo.png) redrawn as vectors.
