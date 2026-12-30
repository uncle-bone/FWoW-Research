# Seasonal looks

The whole site changes its look on special days. Every look has its own small logo in the top bar and its own graphic in place of the start page title. Both are the site's ◭ mark, dressed up. A decoration under the top bar and a moving overlay are optional, for occasions they fit; without a garland the colour strip shows. The dates and the strips come from the party game template (`seasonal/`).

![Every look: logo, decoration under the top bar and title graphic](seasonal-looks.png)

| Look | The mark becomes | Under the top bar | Moves over the page | On the button |
| --- | --- | --- | --- | --- |
| New Year | A party hat | Pennants | Fireworks | Someone in a party hat |
| Lunar New Year | A red envelope with a gold coin | Lanterns | Petals | A smiling lantern |
| Valentine's Day | A pink mark with a heart | Strip | Hearts | Cupid |
| Ramadan | A lit window under a crescent | Strip | Nothing | A lamp under a crescent |
| Eid al-Fitr | A jade mark with a gold star | Stars and crescents | Nothing | A crescent and a star |
| St. Patrick's Day | A green mark with a hat | Strip | Clovers | A leprechaun |
| April Fools' Day | An upside-down jester | Pennants | Confetti | A jester |
| Easter | A painted egg with rabbit ears | Strip | Nothing | A bunny with an egg |
| May Day | A maypole with ribbons | Pennants | Nothing | Someone in a straw hat |
| Mother's Day | A bouquet | Strip | Nothing | A mother and her baby |
| Midsummer | Leaves with a flower crown | Flowers | Petals | Someone in a flower crown |
| August 20 | The Hungarian tricolour, by the Chain Bridge | Pennants | Fireworks | A baker with the new bread |
| Back to school | A set square | Strip | Nothing | A pupil in glasses |
| Oktoberfest | A festival tent | Pennants | Nothing | A man in a feathered hat |
| Halloween | A carved pumpkin | Pumpkins and bats | Bats | A witch |
| Thanksgiving | A slice of pumpkin pie | Strip | Leaves | A turkey |
| Christmas | A tree | A string of lights | Snow | An ice princess |

An overlay never takes a click, and pages with results get less of it, fainter. The button in the top bar stops it in that browser. For Christmas that button is a picture: an ice princess for "Let it snow", crossed out for "Don't let it snow". She is our own drawing, not the film's. With reduced motion set in the system nothing moves.

## Turning a look off

A round picture in the top bar turns today's look off and on. One click covers everything the look has: logo, title graphic, strip or decoration under the top bar, and moving overlay. While the look is on, the picture is crossed out, because a click takes the look away. When it is off, the site looks as it does on an ordinary day, and only the picture stays. On days without a look there is no button.

The choice is kept in the browser for each look (`af.season.<look>`), so turning Christmas off leaves New Year on. Visitors who had stopped the snow with the old button start with the looks off. A system set to less motion never gets the moving overlay.

A new look needs a `name` and an `Icon` of its own, drawn in `src/seasonal/icons.tsx`; the type check fails without them. The button itself is shared (`SeasonButton` in `parts.tsx`).

The art is in `src/seasonal/`, one file per time of year, and is downloaded only on special days.

## Calendar

`SEASONS` in `src/seasonal/calendar.ts` turns this on or off and sets the calendar: Hungary's, with days that start at midnight in Budapest, for every visitor. The visitor's language and location are never used. One look shows at a time, and a one-day event wins over a longer one.

| Look | When | Shown here |
| --- | --- | --- |
| `new-year` | Dec 31 to Jan 1 | Yes |
| `valentines` | Feb 14 | Yes |
| `st-patricks` | Mar 17 | Yes |
| `easter` | Western Easter, Saturday to Monday | Yes |
| `april-fools` | Apr 1 | Yes |
| `may-day` | May 1; first Monday of September in US and CA | Yes |
| `mothers-day` | First Sunday of May in HU; other dates in GB, IE, US, CA, DE, AU, NZ | Yes |
| `hungary-august-20` | Aug 20, HU only | Yes |
| `back-to-school` | Sep 1 to 7 in HU, US, CA, GB, FR | Yes |
| `halloween` | Oct 31 | Yes |
| `christmas` | Dec 1 to 30 (Dec 24 to 30 in the template) | Yes |
| `lunar-new-year` | First 3 days in CN, HK, TW, SG, 2026 to 2030 ([Hong Kong Observatory](https://www.hko.gov.hk/en/gts/time/conversion.htm)) | No |
| `ramadan` | SA, Feb 18 to Mar 19, 2026, as announced | No |
| `eid-al-fitr` | SA, Mar 20 to 22, 2026, as announced | No |
| `midsummer` | SE and FI, Friday between Jun 19 and 25, and the Saturday after ([Swedish Institute](https://sweden.se/culture/celebrations/midsummer)) | No |
| `oktoberfest` | DE, Sep 19 to Oct 4, 2026 and Sep 18 to Oct 3, 2027 ([Munich](https://www.oktoberfest.de/en/)) | No |
| `thanksgiving` | US, fourth Thursday of November; CA, second Monday of October | No |

The looks marked "No" belong to other countries' calendars and show only if the region is changed. Dates that are announced each year stay off until someone adds the confirmed ones.

On the development server, `?season=halloween` before the `#` shows a look on any day.
