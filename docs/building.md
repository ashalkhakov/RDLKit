# Building and testing RDLKit

## Cocoa (Xcode)

Open `RDLKit.xcodeproj` (this folder). Its targets, all Objective-C ARC, macOS 12+:

| Scheme | Product | Role |
| --- | --- | --- |
| **RDLDesigner** | `RDLDesigner.app` | Designer (welcome screen also opens the generator window) |
| **RDLGen** | `rdlgen` | Command-line generator |
| **RDLKit** | `RDLKit.framework` | Generator library |
| **RDLKitUI** | `RDLKitUI.framework` | The viewer and the designer, to embed |
| **RDLKitTests** | `RDLKitTests.xctest` | XCTest for the library (parser, expressions, layout, backends, checker, `.docx` import) |
| **RDLDesignerTests** | `RDLDesignerTests.xctest` | XCTest for the app (editing core, canvas, panels) |
| **RDL** | `RDL.bundle` | UDCode's RDL extension (needs UDCode's SDK in `.deps`) |
| **RDLTests** | `RDLTests.xctest` | XCTest for the extension, against UDCode's document and text model |

RDLDesigner links and embeds `RDLKitUI.framework` and `RDLKit.framework`, RDLGen `RDLKit.framework`; `make -f Makefile.apple` also makes the two frameworks into XCFrameworks (`build/`). Ad-hoc signing (`CODE_SIGN_IDENTITY = "-"`) so it builds without a team.

Xcode 26: every scheme’s Run action expands macros from a real product (`RDLDesigner.app`, `rdlgen`, or `RDLKit.framework`) — never the `.xctest`. If a leftover user scheme still crashes the IDE, delete `RDLKit.xcodeproj/xcuserdata` (and `project.xcworkspace/xcuserdata`) and reopen.

```
xcodebuild -project RDLKit.xcodeproj -scheme RDLDesigner -configuration Debug build
xcodebuild -project RDLKit.xcodeproj -scheme RDLKitTests test
```

There are two test schemes: `RDLKitTests` for the library and
`RDLDesignerTests` for the app. There is no `Package.swift`: SwiftPM is not
part of the build story, which has to work under GNUstep too.
Both are ordinary XCTest; under GNUstep they build as bundles through their
own GNUmakefiles and need `gnustep/tools-xctest`.

## Testing

`make check` on GNUstep and `make -f Makefile.apple check` on the Mac run
everything below; GNUstep's runs in docker (`.tools/gnustep.sh make check`,
from `.tools/gnustep.Dockerfile`, on the stack `.github/pins.env` names).

| Suite | macOS | GNUstep |
| --- | --- | --- |
| RDLKitTests | `xcodebuild -project RDLKit.xcodeproj -scheme RDLKitTests -destination 'platform=macOS' test` | `make -C RDLKitTests run-tests` |
| RDLDesignerTests | `... -scheme RDLDesignerTests ... test` | `make -C RDLDesignerTests run-tests` |
| RDLDesignerUITests | `... -scheme RDLDesignerUITests ... test` | `make -C RDLDesignerUITests run-tests` |
| corpus, macOS against GNUstep | `.tools/xp/xp.sh OUTDIR` (both, with Docker) | |

Anything that draws on GNUstep needs a display: `xvfb-run -a` (the
makefiles use it when there is no `DISPLAY`).

### The designer, driven as a person drives it

`RDLDesignerUITests` runs inside the real application: on macOS as Xcode's
hosted tests (`TEST_HOST` is `RDLDesigner.app`), and on GNUstep as a bundle
the app loads at launch (`RDLDesigner -GSAppKitUserBundles
'("…/RDLDesignerUITests.bundle")'`, which `run-tests` does) and runs once it
has finished launching, exiting with the verdict. The tests post NSEvents to
the application's own queue -- clicks, drags on the canvas, keys typed at a
keyboard's pace, Command keys -- and choose menu items as a click on them
does; they check the report, the file written, the preview's pages and the
windows. What posted events cannot reach is done as near to a person as the
platform allows, and said where it is (`RDLDesignerUITests/RDLUIDriver.h`):
pop-up and context menus are chosen by item, a drop is the drag source's own
pasteboard and the canvas's own `-performDragOperation:`, and the system's
file panels answer the URL the test gives them.

A failing check leaves a picture of every window beside it, in
`RDL_UI_ARTIFACTS` (`RDLDesignerUITests/obj/artifacts` on GNUstep, the
temporary directory on the Mac), and so do the cases that photograph the
panes on purpose (`WIN-01-*`), which is how the layout on GNUstep is looked
at. `RDL_UI_TESTS=Class[.method],…` runs some on GNUstep; Xcode's
`-only-testing:` does on the Mac. Every check holds on both: none waits on
a fix to GNUstep.

The cases are numbered as `RDL-DESIGNER-USE-CASES.md` numbers them.

### The corpus on both platforms

`.tools/xp/` renders every report of the corpus (the Majorsilence examples
and the samples) with `rdlgen` on macOS and on GNUstep and compares them --
the same rasterizer and text extractor for both: page counts and sizes, the
words of each PDF and HTML, and each page's pixels (under 0.5% different).
Both sides have the same fonts: Microsoft's core fonts, which macOS ships and
Ubuntu's installer fetches from Microsoft, and Liberation Sans, from the same
Ubuntu package on both, as the fallback (`NSFont`). What still differs, and
why -- the GNUstep fix it waits on, or what neither side does wrong -- is
listed in `.tools/xp/expected-differences.tsv`; anything else fails. CI runs it on every
push (the `xp` jobs) and keeps the side-by-side report as the `xp-report`
artifact.
