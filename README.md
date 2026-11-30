# Haraka-IT8108-Project

## Design decisions

The Design Document allows the design to evolve as long as every change is documented. These are the places where the app differs from the Figma prototype, and why.

| Decision | Prototype | App | Why |
|---|---|---|---|
| Liquid Glass navigation | Floating white tab bar pill with grey outline icons, a solid peach highlight behind the selected tab, and a solid orange `+` | Same pill-and-circle layout with the orange selected tab and `+`, drawn with iOS 26 Liquid Glass (`glassEffect`) and sized like the system tab bar: 62 pt tall, 21 pt above the bottom of the screen, filled icons with 11 pt labels, and a translucent highlight that slides to the selected tab. Screen content scrolls underneath the bar | Liquid Glass is the native iOS 26 material for navigation (Apple Human Interface Guidelines), and matching the system bar's measurements makes it feel native. It is used for the navigation layer only; cards and lists stay solid so content stays easy to read |
| Dark mode | Light mode only | Every neutral, Tint and Strong colour has a dark appearance, generated in OKLCH with the same hues as the light palette. `ColorContrastTests` checks the pairings against WCAG AA in both modes | The brief requires light and dark mode support |
| iPad | iPhone only | Runs natively on iPad in all orientations. Screens adapt by size class: with room (regular width) they switch to two columns (`AdaptiveColumns`) and card grids (`CardGrid`), and in narrow space (iPhone, or iPad Split View) they keep the prototype's single column. Text keeps the same sizes as on iPhone. The bottom bar keeps a phone-like width, centred | The brief requires the app to work on iPhone and iPad using adaptive layouts. Apple's guidelines say to use the extra space for more content, not to enlarge everything |
| Font | Inter | SF Pro (the iOS system font) | Scales automatically with Dynamic Type, includes Arabic letters (Inter has none, and the app supports Arabic/English), and uses Apple's default 17 pt body size |
| Train Hub search (4.1) | Search bar always visible under the title | Search bar appears when the list is pulled down, as in Mail and Settings | On iOS 26 an always-visible search bar shrinks the title. The large "Train" title is kept, because the Design Document uses large titles to show where the user is |
| Train Hub `+` (4.1) | Round `+` next to the title | Not included | The Design Document gives it no function (it isn't in the screen's element list). The quick-start tiles and the Library already start any workout |
| Exercise video (4.2) | "Tap for form video" | "Tap for form guide": written form tips for each exercise | The app has no exercise videos; the tips give the same guidance |
| Outdoor Run and Yoga tiles (4.1) | "GPS tracked" and "Guided" | "Timed run" and "Timed session" | Both are timed sessions for now, so the labels say what the app actually does. GPS distance can be added with the location work in Feature 5 |
| Heart rate (4.2) | Live bpm from an Apple Watch | Shows "–" | Needs HealthKit and an Apple Watch, which the Simulator demo doesn't have |
| Workout Summary "Done" (4.3) | "Done" in the top bar and "Save Workout" at the bottom | "Save Workout" only | "Done" sat exactly where "End" is on the previous screen, so tapping End twice saved the workout before it could be rated. One primary action per screen |
