<p align="center">
  <img src="Resources/AppIcon.png" alt="Vic Screenshot App icon" width="112" height="112">
</p>

<h1 align="center">Vic Screenshot App</h1>

<p align="center">Capture a region, annotate it with arrows, rectangles, and text, and paste it anywhere.</p>

Vic Screenshot App lives in the macOS menu bar. Its resizable editor gives you room to annotate beyond the edges of a screenshot and expands the copied image to include those marks.

## Build and launch

Requires macOS 14 Sonoma or later and Xcode or the Xcode Command Line Tools with Swift 5.9 or later.

```sh
git clone https://github.com/alcedo/mac-os-screenshot-tool.git
cd mac-os-screenshot-tool
./build.sh
open "Vic Screenshot App.app"
```

On your first capture, grant screen recording access in **System Settings → Privacy & Security → Screen & System Audio Recording**, then quit and reopen the app. On some macOS versions, this setting is labeled **Screen Recording**.

## Capture and annotate

1. Press **Control–Option–Command–4** or choose **Capture** from the menu bar icon, then drag to select a region.
2. Choose **Arrow** or **Rectangle** and drag to draw, or choose **Text** and click where you want to type a label. Hold **Shift** while dragging a rectangle to make it a square.
3. Click one of the five color swatches in the title bar to change the color of the next annotation.
4. Press **Command–C** to copy the result and close the editor. Paste the image into your destination app.

| Key | Action |
| --- | --- |
| `A` | Select the arrow tool |
| `R` | Select the rectangle tool |
| `T` | Select the text tool |
| `⌘ Z` | Undo the last annotation |
| `Esc` | Cancel region selection or close the editor |

Open **Settings…** from the menu bar icon to change the capture shortcut or choose a custom annotation color.

## Tests

```sh
./test.sh
```

:)
