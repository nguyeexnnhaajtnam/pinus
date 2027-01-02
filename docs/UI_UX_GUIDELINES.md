# Pinus UI guidelines

The welcome screen follows the approved mockup: two overlapping glass squircles, the lowercase
`pinus.` wordmark, fixed copy with a pen stroke under "two.", and a heart with three rays. The logo,
wordmark, and drawings are vectors in `pinus_logo.dart` and `welcome_screen.dart`. Headings use an
ASCII subset of Quicksand, the closest open match to the mockup. All other text uses Plus Jakarta Sans
with no letter spacing, which covers names and notes in Vietnamese. Only the Google and Apple buttons
keep the fonts those companies ask for.

`confirm` asks before anything that is hard to undo: a short question, one sentence on what happens, a
filled button that names the action, and Cancel below it.

Authentication, pairing, Home, memory, and Settings screens use pill buttons and, in the dark theme,
the near-black violet page `#0E0011`. Both come from `CherryMilk.authentication`.

Account pages ask one question at a time. `AuthForm` centers the question and its rounded fields,
keeps the action at the bottom above the keyboard, and enables it once the answer can be sent.
Registration asks for email, password, and name, and Back returns to the previous answer. Pinus has
no usernames. The password is asked for once and can be shown, so there is no second field to confirm
it.

Pairing uses the same pages: inviting, waiting, and entering a code are separate, each with one main
action. Inviting opens the system share sheet, and the whole shared message can be pasted as the code.
The copy button confirms on itself because a snack bar would cover the actions. After accepting, the
two people's squircles come together around a heart.

The Google and Apple buttons follow each company's rules instead of the Cherry Milk palette. See
[Authentication](AUTHENTICATION.md#provider-buttons).

Cherry Milk is defined by the Flutter `CherryMilk` theme. Use its neutral content surfaces,
selective cherry actions, and separate destructive styles. Keep original photo and video colors.
Settings uses the same page: the person's initial and name, then grouped cards for Appearance, Space
(only when paired), and Account. Appearance is three tiles; the chosen one has an accent outline.

New memory and Edit memory are one full page: media tiles, a note, and a location that stays closed
until it is wanted. Memory shows one rounded photo or video at a time with dots for the rest, then who
added it, the date, note, and place. Tapping opens the media on the whole screen, which is always dark:
swipe for the next one, pinch or double-tap to zoom, and pull down to close.

The existing squircle grid, Map shell, creator action, memory details, and settings share the theme.

After sign-in an unpaired user sees pairing onboarding. The protected shell appears after
the backend supplies an active Space ID. A successful user-initiated acceptance or Space
selection can show the two squircle avatars before Home. Reduced-motion users enter immediately.
Ordinary session restoration skips this effect. Settings contains unpairing, leaving
after the wait, and account deletion.

Home has Map and Space destinations only. The create action remains separate. Map is
a flat, muted map on which photos stand out: pins are framed squircles, the selected pin has the
cherry frame, and nearby pins join into a numbered group. The list button offers the same places
without the map, which is also the way in for screen readers. The map asks for the location once,
when it is first opened, and later only through the location button. Navigation
follows the Material 3 Expressive floating toolbar: a pill with a tinted selected tab, and the squircle
create button beside it. iOS uses the same bar until native Liquid Glass is built and verified.
