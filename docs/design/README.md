# V3 design

The design and implementation reference is
[V3 — Card trail](v3-card-trail.md). It describes what is
delivered, what is missing and the visual rules to keep.

The decisions per area (course, lessons, vocabulary, quiz, languages,
navigation) are in [map/](map/app-map.md). Every design decision must
update the matching note, then the V3 reference when it affects the
vertical slice.

The only HTML prototype kept is
[the V3 plateau preview](mockups/v3-home-plateau-preview.html). Production
surfaces, ripples and animations stay drawn in Flutter; do not
introduce a raster asset to simulate them.
