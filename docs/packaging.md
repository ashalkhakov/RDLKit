# Continuous integration, packaging and releases

## Building, continuous integration and releases

RDLKit is built the familiar way, on each platform with its own makefile:

```sh
# GNUstep (the stack .github/pins.env names; .tools/gnustep.sh runs these in a box with it)
make && make check && make install
# macOS (Sparkle's XCFramework in .deps/, by .github/pins.env)
make -f Makefile.apple && make -f Makefile.apple check
make -f Makefile.apple install DESTDIR=out
```

`make check` is the same on both: no macOS-only imports
(`Scripts/check-imports.sh`), both XCTest suites (under `xvfb` on GNUstep,
because AppKit drawing needs a display), the designer's UI tests run inside
RDLDesigner, and `rdlgen` checking a sample report and rendering it to HTML
and PDF (`Scripts/rdlgen-smoke.sh`), and the example host's `--self-test`
(`Examples/ReportHost`: the viewer and the designer embedded, with the host's
rows). On GNUstep it also installs the libraries into a staging directory and
builds against them (`Scripts/installcheck.sh`), which `make -f Makefile.apple
installcheck` does on the Mac with the XCFrameworks. On macOS it also
scores the parser against the RDL corpus, and fails if any file parses to
nothing or if fewer than 79 of the 86 still lay out.

One workflow, `.github/workflows/build.yml`, runs on every push and `v*` tag.
It calls gnustep-release-actions' `linux.yml` and `macos.yml`, the same as
every repository's: they fetch what `.github/pins.env` names (the GNUstep
stack gnustep-patches publishes, Sparkle), run the commands above, and
package what was installed. Every push uploads artifacts kept two weeks,
unsigned and named for the version: `RDLDesigner-macOS-<version>`, the
AppImage, `RDLKit-<version>-x86_64.AppImage`, and the library's archives
(`library: true`), `rdlkit-<version>-apple.zip` and
`rdlkit-<version>-ubuntu22.04-x86_64.tar.xz` / `-aarch64.tar.xz` (see [embedding.md](embedding.md#the-libraries)). A tag (or the workflow run by
hand with one) also releases them: RDLDesigner signed and notarized, with the
Sparkle appcast its Check for Updates… reads, and the AppImage with its update
information, attached to the release. Two more jobs, `xp-macos` and `xp`,
render the corpus on both platforms and compare them (see [building.md](building.md#testing)); the
side-by-side report is their `xp-report` artifact.

* **Linux** — one AppImage carrying both programs, made by
  gnustep-release-actions' `appimage` from what `make install` put in
  `/opt/gnustep` (`.github/release/appimage.conf`): the GNUstep runtime, the
  Eau theme, DejaVu and Liberation fonts, and an opener installed as `open`
  and `xdg-open` in the image's GNUstep tools directory (`NSWorkspace` looks
  there before `$PATH`, so without it the About panel's website link did
  nothing). Run the designer by launching the image (a report's path opens
  it), and the CLI as `./RDLKit-*.AppImage rdlgen report.rdl --check`. On a
  clean Ubuntu it is checked that way.
* **macOS** — `RDLDesigner.app`, which updates itself with Sparkle
  (RDLDesigner ▸ Check for Updates…; `RDLUpdater`). Signing and notarizing
  take the repository's `production` environment's secrets; without them the
  build still produces artifacts, marked `-unsigned`.

The AppImage bundles DejaVu and Liberation, and the Microsoft core fonts if
they are installed on the builder. That is the point of bundling any: it is
what stops a report laying out differently on a machine that has none of the
fonts it names. See [Fonts and layout across platforms](rdl-support.md#fonts-and-layout-across-platforms).
