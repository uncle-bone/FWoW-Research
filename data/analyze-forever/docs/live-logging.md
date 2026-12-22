# Live logging

Follow a report that is still being uploaded.

## Built: a refresh button

Beside the pull list, on fight selection and on every pull, a button asks for the pull list again and shows how old it is.

* New pulls appear without a page reload. The open pull stays as it is and is not analyzed again.
* A pull that is still going (`inProgress`) is left out until it ends. An upload that broke off may leave that mark on for good
  (not confirmed), so ten minutes after its last logged moment a pull is shown anyway.
* A list younger than 15 seconds is not asked for again. `/api/wcl` keeps its copy equally long, so visitors without a sign-in
  share one answer (per Cloudflare location).

## Not built: checking by itself (owner, 2026-12-22: button only for now)

If it is wanted later: check about every 60 seconds, only while the tab is visible and the last pull is recent, and tell about a new
pull with a toast ("New pull: Chillhowl, wipe 34%") that links to it. The page never jumps there by itself. Stop when 80 percent of
the hour's points are used.

## Limits

Measured 2026-12-22 with `rateLimitData`, and from Warcraft Logs'
[API documentation](https://www.archon.gg/wow/articles/help/api-documentation).

* Our client has 1,000 points an hour, of which 250 may go to rankings. They reset together every hour.
* **Every question costs at least 1 point**, however small. A question with only the fights costs 1, our full `report` question 2.
  One question every 5 seconds would be 720 points an hour, every 60 seconds 60.
* All data of the Chillhowl pull costs about 14 points; its Gameplay tab alone costs 8, 6 of them for rankings.
* A signed-in visitor has a small pool of their own that is spent first. After that the app's points are used.
* Visitors without a sign-in share the site's own allowance. Its size has not been measured; probably also 1,000.
* Warcraft Logs advises keeping the fight list of a live report for 5 to 10 minutes.

## To find out with a real live log

* How soon after a pull ends Warcraft Logs lists it.
* Whether `inProgress` behaves as its name says.
