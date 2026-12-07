# APS (removed 2026-12-06)

The Active Protection System (an automatic interceptor with its own charge bar and a large
regenerating reserve, effectively a second health bar) was **removed** in the glass-cannon shift.
Hard-kill defense now comes only from fitted point-defense weapons in PD mode (autocannon, flak,
interceptor missiles, the CIWS gun) and from not being hit at all. See `glass_cannon.md`.

What it was, for history: each ship engaged one incoming round per intercept interval inside its
APS range, rolling the round's intercept chance and spending APS charge; APS regenerated from a
finite reserve. It lives in git history before the glass-cannon commit.
