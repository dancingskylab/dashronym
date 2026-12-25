# Dashronym artwork

![Dashronym, inline definitions for Flutter](../../assets/dashronym.png)

The [standalone mark](../../example/web/mark.svg) uses a speech bubble
inside the D and three dashes from the inline underline. The wordmark is
drawn with paths. The supporting copy uses Avenir Next with system fallbacks.

Run `dart docs/brand/generate.dart` from the project root to regenerate the
SVG banner and the example's icon. Check the [banner](banner.svg) at a narrow
width and on both light and dark backgrounds.

To export the README image on macOS, run the following from the same folder
with Chrome installed. This keeps the lettering consistent across readers.

```sh
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
  --headless --no-first-run --disable-background-networking --disable-sync \
  --user-data-dir="$(mktemp -d)" --hide-scrollbars \
  --default-background-color=00000000 --window-size=1280,312 \
  --force-device-scale-factor=1 --screenshot="$PWD/assets/dashronym.png" \
  "file://$PWD/docs/brand/banner.svg"
```

Keep the Markdown alt text in sync with the example in the illustration.
The PNG is for package documentation. Applications using Dashronym don't
need to declare any assets.
