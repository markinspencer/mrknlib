# Windows verification

On Windows x64 on 2026-12-23, an 89-character temporary root caused a
disposable nested bare Git push to fail while creating its temporary object
directory, before the assertion. A 31-character standard temporary root
passed the focused case and all 138 tests. Use ordinary short TEMP and TMP
paths for nested Git fixtures. Scope graphics temporary paths to the graphics
processes that need them.

Recheck with `python -B -m unittest discover -s verification -p test_retention.py -k populated_bare_repository`.
Inspect the Git error if setup fails before the assertion.

For stable SDL pointer captures, align the owned client with the stationary
physical cursor and direct input only to the owned window. Compare the event
log with the injected coordinates and settled frames with the physical cursor
relative to the client. In the same Windows session, a second press logged
(454, 222) while the settled pointer returned to (320, 180). Repeat the press
and inspect both the event log and settled capture when checking input.
