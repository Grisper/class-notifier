# Class Notifier

Plugin for info-beamer's **HD Image/Video Player V2**.

    Google Sheet ──(every 10 min)──> service ──> schedule.json ──> zz-plugin.lua ──> screen
                                        │
                                        └── last good copy kept on the Pi for Wi-Fi failures

| Added to the setup as | Shows |
|---|---|
| Overlay | Fullscreen class notice, 5 min before to 5 min after each period starts |
| Slot in the content cycle | Upcoming assessments of all levels, soonest first, with days left |

The note below the classes is the option "Note below the classes". Leave it
empty to hide it.

## Google Sheet

| Tab | Columns | Notes |
|---|---|---|
| Timetable | Day, Period, Class, Room, Teacher | Period `4` or `5-6`. A double shows a notice for each period. |
| Periods | Days, Period, Start, End | Days `Mon-Thu` or `Fri` |
| Assessments | Level, Assessment, Syllabus, Date, A, B, C, D, E, F | `Date` is for the whole level. A to F override it for single classes. |

Extra rows above the header are ignored. In Assessments, any extra column with a
header of up to 4 characters counts as a class.

Levels: 7th, 8th, 1EM, 2EM, 3EM, 4EM, AS, A2, CPC, PAES.

Add the plugin to several slots to show assessments between videos. Tick the
levels of each slot, for example 7th and 8th. Nothing ticked means all levels.

How assessments behave:

- Each level shows only its next assessment (option "Upcoming assessments per level").
- Classes sharing a date share a line. A date disappears the day after.
- An assessment stays until its last class has sat it. Then the next one appears.
- No date shows as "To be announced". Text such as `Week 12` is shown as typed.
- Dates within 7 days are bold.
Sharing must be "Anyone with the link: Viewer". Never put pupil names in this sheet.

## Good to know

- Keep one slot in the content cycle that is always scheduled. Overlays do not
  run while the player shows its fallback image.
- "Pretend it is now" (for example `2027-03-08 09:31`) tests any moment. Clear it afterwards.
- Rows that cannot be read are skipped and logged as `CHECK SHEET` in the device log.
- There is no holiday calendar. Assign another setup, or add a schedule
  condition to the overlay group, during holidays.

Fonts: Liberation Sans (SIL Open Font License 1.1).
