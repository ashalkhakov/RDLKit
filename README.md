# RDLKit

[![Build](https://github.com/ashalkhakov/RDLKit/actions/workflows/build.yml/badge.svg)](https://github.com/ashalkhakov/RDLKit/actions/workflows/build.yml)

A native **Report Definition Language** (RDL, the format of SQL Server Reporting
Services and Report Builder) toolkit in Objective-C, for **macOS, Linux and
Windows** (Cocoa and GNUstep). It reads an `.rdl` report, binds it to data and
parameters, and renders it to **PDF**, **HTML** or **ZPL** (Zebra label
printers), all locally, with no report server. RDLKit is in four parts:

- **RDLKit** is the generator library, and **`rdlgen`** is its command-line tool.
- **RDLKitUI** is the report viewer and the report designer, as components an
  application puts in its own windows.
- **RDLDesigner** is a report designer laid out the way Report Builder's is, a
  thin application over RDLKitUI.
- **RDL for UDCode** is the same designer as a [UDCode](https://github.com/ashalkhakov/UDCodeKit)
  extension, with the report as part of a project.

| macOS | Linux (GNUstep) |
|:---:|:---:|
| ![The designer on macOS](Screenshots/designer-macos.png) | ![The designer on GNUstep](Screenshots/designer-gnustep.png) |
| ![The viewer on macOS](Screenshots/viewer-macos.png) | ![The preview on GNUstep](Screenshots/viewer-gnustep.png) |

## Get it

Download from [Releases](https://github.com/ashalkhakov/RDLKit/releases/latest):

| Platform | Download | Contains |
|---|---|---|
| macOS 12+ | `RDLDesigner-macOS-*.zip` | The signed, notarized designer. It updates itself (*Check for Updates…*). |
| Linux x86_64 | `RDLKit-*-x86_64.AppImage` | The designer, plus `rdlgen` (`./RDLKit-*.AppImage rdlgen report.rdl …`). Updated by AppImageUpdate or Gear Lever. |
| Windows x64 | `RDLDesigner-*-win64.msi`, `RDLDesigner-*-win64-portable.zip` | The designer, with `rdlgen` beside it. The installed one updates itself. |
| UDCode 0.22+ | `rdl-*-<platform>.udcx` | The designer as a UDCode extension ([docs/UDCODE.md](docs/UDCODE.md)). |
| Developers | `rdlkit-*-apple.zip`, `rdlkit-*-ubuntu22.04-<arch>.tar.xz`, `rdlkit-*-windows-clang64-x86_64.tar.xz` | The libraries and headers to build an application on ([docs/embedding.md](docs/embedding.md)). |

Every push also uploads unsigned builds to its [Actions run](https://github.com/ashalkhakov/RDLKit/actions), kept for two weeks.

To render a report from the command line:

    rdlgen report.rdl -o report.pdf -p Region=North
    rdlgen label.rdl -o label.zpl --dpi 300
    rdlgen report.rdl --check        # report the problems, render nothing

To build from source:

    # macOS, with Sparkle's XCFramework in .deps/ (see docs/building.md)
    make -f Makefile.apple && make -f Makefile.apple check
    # Linux, with the GNUstep stack .github/pins.env names
    make && make check

Details: [docs/building.md](docs/building.md) · [docs/packaging.md](docs/packaging.md).

## What works

- **RDL 2016:** reports are read and written in the 2016 grammar. Older ones
  (2003, 2005, 2008 and 2010) are upgraded on read, as SSRS upgrades them.
  Elements RDLKit doesn't read are kept and written back where they were.
- **Report items:**
  - textboxes with rich text, lists and HTML markup
  - lines, rectangles and images
  - tablixes, which cover tables, matrices and lists: nested, recursive and
    adjacent groups, totals, a column span across groups, and pagination
    across and down
  - subreports
  - charts: column, bar, line, area, pie, scatter, bubble, range, stock,
    funnel, polar and radar, with their legends, axes, data labels and palettes
  - QR, Data Matrix, Aztec and PDF417 codes, and Code 128, Code 39 and ITF-14
    bar codes, drawn as shapes and sharp on a label printer
- **Expressions:** the Visual Basic that SSRS compiles, following VB's
  semantics:
  - VB's types and operators
  - Report Builder's function library and the aggregates
  - `Lookup`, `Globals!`, `User!`, `Parameters!` and `Variables!`
  - .NET members
  - the report's own `Code`
- **Formatting:** numbers and dates are formatted the way .NET formats them,
  in the report's `Language` or the reader's. Labels can be localised from
  `.strings` tables.
- **Parameters:** handled the way a report server handles them: types,
  multiple values, lists of valid values read from datasets, cascading, and
  the prompts placed on the report's parameter grid.
- **Data:** JSON (with JSONPath), XML (with XPath), CSV and fixed-width text.
  A document can sit beside the report or be carried inside it. An
  application can also supply rows directly, including its own key-value
  coding objects.
- **Pagination:** page breaks, `KeepTogether`, repeated headers, page
  columns, and page names and numbers by section.
- **Label printers:** ZPL II with text, rules, QR and bar codes as the
  printer's own fields, at its resolution and in its fonts
  ([docs/rdl-support.md](docs/rdl-support.md#label-printers-zpl)).
- **Designer:** follows Report Builder's layout:
  - report data, the canvas and the row and column groups
  - the Parameters pane, the inspectors, an expression editor, a problems list
  - a preview, and export to PDF and HTML
  - a new-report wizard that can start from a Word document
- **Checker:** `rdlgen --check` and the designer's Problems list
  type-check every expression without running the report.
- **Portable:** each push builds and tests on macOS and on GNUstep. A
  comparison renders every sample report on both platforms and checks they
  agree. 79 of the 86 Majorsilence sample reports lay out
  ([RDL-COVERAGE.md](RDL-COVERAGE.md)).

## Limitations

- **No report server.** Data comes from documents, not databases, and
  there are no shared data sources. A report is opened from disk.
- **Not supported yet:**
  - gauges and maps
  - `Toggle`, `InteractiveSort`, the document map, and drillthrough and
    bookmark actions
  - hatched backgrounds
  - fixed headers while scrolling. They are kept, but `RepeatOnNewPage` is
    what paginates.

  An item RDLKit skips is listed in the report's warnings. The full list is
  in [RDL-SPEC-GAPS.md](RDL-SPEC-GAPS.md) and
  [RDL-DESIGNER-GAPS.md](RDL-DESIGNER-GAPS.md).
- **Fonts decide pagination.** A report lays out with the fonts the
  rendering machine has, so it can break differently where the fonts it
  names are missing. The AppImage bundles the common ones
  ([docs/rdl-support.md](docs/rdl-support.md#fonts-and-layout-across-platforms)).
- **GNUstep:** the Linux and Windows builds use a patched GNUstep. The fixes
  live in the shared [gnustep-patches](https://github.com/ashalkhakov/gnustep-patches)
  repository.

## Architecture

One portable library under the apps, the same code on Cocoa and GNUstep.

```mermaid
block-beta
    columns 4
    designer["RDLDesigner"] udcode["RDL for UDCode"] host["Your app"] rdlgen["rdlgen"]
    ui["RDLKitUI — viewer · designer (canvas, panes, inspectors, preview)"]:3
    space
    kit["RDLKit — upgrader · parser · writer · data · expressions · checker · layout · PDF, HTML and ZPL backends"]:4
    cocoa["macOS — Cocoa"]:2
    gnustep["Linux, Windows — GNUstep"]:2
```

Each layer uses only the one below it. The designer and the viewer hold no
report logic: they edit and show the model RDLKit keeps.

```mermaid
flowchart LR
    rdl[".rdl file"] --> up["RDLUpgrader"] --> parse["RDLParser"] --> report["RDLReport"]
    data[("Documents,<br/>host rows")] --> eval["RDLDataEvaluation<br/>parameters · datasets"]
    report --> eval --> layout["RDLLayoutEngine<br/>pages"] --> backend["PDF / HTML / ZPL<br/>backend"]
    report --> checker["RDLChecker"]
```

| Path | What |
|---|---|
| `RDLKit/` | The generator library: model, upgrader, parser and writer, data, expressions (`MiniVB/`), checker, layout, backends, `.docx` importer |
| `RDLKitUI/` | The viewer and the designer, with their XIBs |
| `RDLGen/` | `rdlgen` |
| `RDLDesigner/` | The designer app around RDLKitUI |
| `UDCodeExtension/` | The UDCode extension |
| `Examples/ReportHost/` | The smallest application embedding the viewer and the designer |
| `RDLKitTests/` · `RDLDesignerTests/` · `RDLDesignerUITests/` | The library's tests, the designer's tests, and the designer driven as a person drives it |
| `Examples/majorsilence/` | Sample reports from the Majorsilence project (Apache 2.0), the coverage corpus |
| `docs/` | Design notes and the documentation below |

## Documentation

- [Building and testing](docs/building.md) · [Packaging and releases](docs/packaging.md)
- [Using RDLKit in an application](docs/embedding.md): the libraries, the
  generator API, and the viewer and designer as components
- [What RDLKit supports of RDL](docs/rdl-support.md): the supported subset,
  charts, recursive groups, units, localisation, fonts
- [Data](docs/data.md): binding rows and data sources
- [Checking and importing](docs/checking-and-importing.md): the checker and the
  `.docx` importer
- [Design](docs/DESIGN.md): objects by their responsibilities
- [RDL in UDCode](docs/UDCODE.md)
- Gap lists: [the spec](RDL-SPEC-GAPS.md), [the designer](RDL-DESIGNER-GAPS.md);
  [the designer's use cases](RDL-DESIGNER-USE-CASES.md);
  [coverage](RDL-COVERAGE.md)

## License

RDLKit is under the [LGPL 2.1](LICENSE), so linking it doesn't put the GPL on
your program.

`Examples/majorsilence/` is not RDLKit's. Those reports come from the
Majorsilence Reporting project and stay under the Apache License 2.0
(`Examples/majorsilence/LICENSE`, `NOTICE`). They ship alongside RDLKit as data.
Apache 2.0 code can't be copied into RDLKit's LGPL 2.1 sources.

Two encoders are vendored unchanged: Project Nayuki's QR Code generator (MIT,
`RDLKit/qrcodegen/`) and part of zint's backend (BSD 3-clause, `RDLKit/zint/`).
