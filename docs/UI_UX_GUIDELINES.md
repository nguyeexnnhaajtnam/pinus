# Pinus UI guidelines

The welcome screen follows the approved mockup: two overlapping glass squircles, the lowercase
`pinus.` wordmark, fixed copy with a pen stroke under "two.", and a heart with three rays. The logo,
wordmark, and drawings are vectors in `pinus_logo.dart` and `welcome_screen.dart`. Headings use an
ASCII subset of Quicksand and other fixed copy uses Figtree, the closest open matches to the mockup.
Authentication screens use pill buttons and, in the dark theme, a near-black violet page. Both come
from `CherryMilk.authentication`.

Account pages ask one question at a time. `AuthForm` centers the question and its rounded fields,
keeps the action at the bottom above the keyboard, and enables it once the answer can be sent.
Registration asks for email, password, and name, and Back returns to the previous answer. Pinus has
no usernames.

Pairing uses the same pages: inviting, waiting, and entering a code are separate, each with one main
action. The copy button confirms on itself because a snack bar would cover the actions.

The rose Google button follows the mockup. Its white label is below the WCAG AA contrast ratio, and
Google's branding guidelines do not allow the fill. See [Authentication](AUTHENTICATION.md).

Cherry Milk is defined by the Flutter `CherryMilk` theme. Use its neutral content surfaces,
selective cherry actions, and separate destructive styles. Keep original photo and video colors.
Settings uses the same page: the person's initial and name, then grouped cards for Appearance, Space
(only when paired), and Account. Appearance is three tiles; the chosen one has an accent outline.

New memory and Edit memory are one full page: media tiles, a note, and a location that stays closed
until it is wanted. Memory shows rounded media, then the date, note, and place.

The existing squircle grid, Map shell, creator action, memory details, and settings share the theme.

After sign-in an unpaired user sees pairing onboarding. The protected shell appears after
the backend supplies an active Space ID. A successful user-initiated acceptance or Space
selection can show the two squircle avatars before Home. Reduced-motion users enter immediately.
Ordinary session restoration skips this effect. Settings contains the mutual unpair workflow.

Home has Map and Space destinations only. The create action remains separate. The existing
Map shell presents saved places in 2D pending Phase 4 mapping work. Navigation
follows the Material 3 Expressive floating toolbar: a pill with a tinted selected tab, and the squircle
create button beside it. iOS uses the same bar until native Liquid Glass is built and verified.
