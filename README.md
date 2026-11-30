# Haraka-IT8108-Project

## Design decisions

The Design Document allows the design to evolve as long as every change is documented. These are the places where the app differs from the Figma prototype, and why.

| Decision | Prototype | App | Why |
|---|---|---|---|
| Liquid Glass navigation | Floating white tab bar pill and a solid orange `+` | Same shape, colours and position, drawn with iOS 26 Liquid Glass (`glassEffect`). Screen content scrolls underneath the bar | Liquid Glass is the native iOS 26 material for navigation (Apple Human Interface Guidelines). It is used for the navigation layer only; cards and lists stay solid so content stays easy to read |
| Dark mode | Light mode only | Every neutral, Tint and Strong colour has a dark appearance, generated in OKLCH with the same hues as the light palette. `ColorContrastTests` checks the pairings against WCAG AA in both modes | The brief requires light and dark mode support |
| iPad | iPhone only | Runs natively on iPad in all orientations. The bottom bar keeps a phone-like width, centred | The brief requires the app to work on iPhone and iPad |
| Font | Inter | SF Pro (the iOS system font) | Scales automatically with Dynamic Type, includes Arabic letters (Inter has none, and the app supports Arabic/English), and uses Apple's default 17 pt body size |
