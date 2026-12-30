# RDLKit — RDL generator

**Component 1.** Native Objective-C (ARC) library: RDL files + data sources + input parameters → laid-out pages, then a **backend**.

Backends today: **PDF** (AppKit, which GNUstep implements too) and **HTML**
(Foundation). Builds and tests on **Cocoa** and on **GNUstep** — both are CI
jobs, and the Linux build ships as an AppImage. No Swift, no UIKit.

The designer lives in `../RDLDesigner`. CLI: `../RDLGen`. Tests: `../RDLKitTests` (XCTest on Mac).

## Pipeline

```
RDL XML / RDLReport
        │  read the data sources it names (JSON / XML / CSV), parameters
        ▼
RDLLayoutEngine          expands Tablix (TablixBody + row hierarchy → row instances,
                         GroupExpressions, TablixHeader, Filters/Sort, NoRowsMessage,
                         RepeatOnNewPage / RepeatColumnHeaders, body pagination)
        ▼
NSArray<RDLLaidOutPage *>   Textbox, Line, Rectangle, Image, Chart only — no Tablix
        ▼
id<RDLBackend>  -renderPages:title:     PDF, HTML or ZPL
```

Backends paint the elements they are given, they do not lay out elements.

```
NSArray *pages = [RDLGenerator pagesForReport:report parameters:params];
NSData *html = [backend renderPages:pages title:report.name];
```

## Data sources

A data source is a document, not a connection: this is a local report viewer,
so the data is a file the host has or content carried in the report. Shared
data source references and database providers are deliberately absent — they
belong to a report server.

| Provider | Connect string | Query |
| --- | --- | --- |
| `JSON` | `jsondoc=orders.json`, `jsondata={…}` | JSONPath — `$.Order[*]`, `$..Line`, `[?(@.price < 10)]` |
| `XML` | `xmldoc=orders.xml`, `xmldata=<Orders>…` | XPath — `//Order` |
| `CSV` | `stock.csv;HasHeaders=true;Delimiter=Tab` | — (the file is the rows) |

`RDLDataBinder` reads them, one binder per bind: it resolves relative documents
against the report's own file, refuses `http(s)` unless the host opts in, and
collects a note per source it could not read rather than failing the report.
Reading also types the columns a dataset did not declare — JSON says what its
values are, so numbers, booleans and ISO dates come back as themselves; text
formats are left as strings rather than guessed.

## Language and units

`Report/Language` and per-item `Style/Language` decide how numbers, currency
and dates are written — a culture code or an expression (`=User!Language`,
`=Parameters!Culture.Value`) — and `User!Language`, the reader's own culture, is
passed per render. `rd:ReportUnitType` is remembered, so a document authored in
centimetres is written back in centimetres; geometry stays in inches inside the
kit, RDL's own default.

## RDL model (MS-RDL 2010/01 subset)

`RDLItem` is a ReportItem. `type` is the element name (Textbox, Line, Rectangle, Image, Tablix, Chart). `List` is parsed as a single-cell grouped Tablix.

ReportItem features: `Visibility/Hidden` (static or expression), `ActionInfo/Hyperlink`, `ZIndex`, `CanGrow` (textboxes grow, pages reflow), multi-`Paragraph`/`TextRun` textboxes with per-run styles (font, weight, style, color, decoration; per-paragraph `TextAlign`) preserved through the model, both backends and the writer, `EmbeddedImages` + Image `Source`/`Sizing`, style properties as `=` expressions (evaluated per instance), per-side borders and padding rendered by both backends.

Tablix follows the spec:

- `TablixBody` → `TablixColumn` / `TablixRow` / `TablixCell` / CellContents (`ColSpan` / `RowSpan`)
- `TablixColumnHierarchy` / `TablixRowHierarchy` → `TablixMember`
- static member vs `Group` (`GroupExpressions`, nested members, `TablixHeader`)
- `Group/Parent` — a recursive hierarchy: rows nested by matching a row's parent key to another row's group key, emitted depth first, with `Level()` as the depth and aggregates accepting the `Recursive` flag over a node's subtree. Orphans become roots and a looping parent chain is broken rather than hung on
- `FixedColumnHeaders` / `FixedRowHeaders` / `FixedData` — carried through the model and the writer; interactive-viewer properties that neither paginated backend can act on
- one dynamic column-group member pivots columns (crosstab): each group instance repeats the body column, `TablixHeader` becomes the column caption, and cell aggregates evaluate over the row-rows ∩ column-rows intersection
- `Filters`, `SortExpressions`, `PageBreak` (Between / Start, plus `ResetPageNumber` / `PageName`), `KeepTogether`
- `NoRowsMessage`, `RepeatColumnHeaders` / `RepeatRowHeaders`, `TablixCorner`
- group-scoped `Sum` / `Count` (current group rows, or a named dataset)

A builder: `columnSpecs` / `headerHeight` / `rowHeight` / `rowGroups` / `columnGroups` / `showGrandTotal` describe a new header + details table plainly, and `-rebuildTablix` builds those structures from them (header + optional group header + details + subtotal footer). Assigning the spec has no side effect, so the order the properties are set in does not matter. They are inputs for making a tablix, not a view of one: the parser does not recover them from a file, and nothing rebuilds a tablix that already has a body.

Parameters support `Nullable`, `MultiValue` (array values, `Parameters!P.Count`), `ValidValues` and typed coercion (Integer/Float/Boolean/DateTime), with defaults that may be `=` expressions. `Body/Style` paints a page-wide background. `GaugePanel`, `Map` and `CustomReportItem` are read but not rendered: the report opens, each becomes an `RDLUnsupportedItem` that keeps its place on the page, and a warning in `report.warnings` (and from the checker) names it. A custom item draws its `AltReportItem`, as SSRS does when the extension is not installed; anything else draws a bordered placeholder that says what should be there. The element is kept verbatim and written back on save, so opening and saving a report does not lose a gauge, a map or a barcode.

A `Subreport` renders another report inside this one. The element carries a `ReportName`, the `Parameters` handed over (each a `Value` expression, optionally `Omit`ted) and a `NoRowsMessage`; nothing in the model reads a file, so [RDLSubreportLoader](RDLSubreportLoader.h) is what finds the definition a name points at — beside the report that names it, as MS-RDL specifies — parses it, binds its data and hands it to the item. The parameter expressions are evaluated where the `Subreport` sits, so one in a tablix detail row reads that row's fields: that is master-detail. A subreport whose definition was never loaded renders as the spec's "Error: Subreport could not be shown", and the detail row grows to fit what the subreport shows.

## Public entry

`RDLGenerator` is the façade:

| Method | Role |
| --- | --- |
| `bindJSONString:toDataSet:inReport:error:` | Bind a JSON array of objects to a named dataset |
| `pagesForReport:parameters:` | Layout (header / body / footer, tablix expansion) |
| `pagesForReport:parameters:userLanguage:` | The same, rendered for a reader in that culture |
| `renderReport:parameters:usingBackend:userLanguage:` | Render for that reader in one call |
| `renderPages:title:usingBackend:` | Backend paints laid-out pages |
| `backends` / `backendNamed:` | PDF, HTML and ZPL |
| `PDFForReport:parameters:` | AppKit PDF of the laid-out pages |
| `HTMLStringForReport:parameters:` | HTML of the same pages |
| `PDFFromXML:` / `HTMLFromXML:` | Parse RDL XML and render in one call |

## Internals

| Class | Role |
| --- | --- |
| `RDLParser` / `RDLWriter` | RDL 2010 XML ↔ `RDLReport` |
| `RDLExpression` (in `MiniVB/`) | VB-style expressions: tokenize → AST → bytecode → execute. Fields/Parameters/Globals/User, IIf/Switch, And/AndAlso/Or/OrElse/Not, Like, Lookup/LookupSet/Previous, Join/Split, aggregates incl. StDev/Var/RunningValue (group or named dataset), calculated fields, Format, string/math/date |
| `RDLLayoutEngine` | Banded pages + tablix expansion → laid-out elements |
| `RDLView` | Flipped `NSView`; stacked pages; PDF from pages |
| `RDLPDFBackend` | PDF backend (`renderPages:`) |
| `RDLHTMLBackend` | HTML backend (`renderPages:` / `HTMLStringForPages:`) |
| `RDLZPLBackend` | ZPL II backend for label printers (`renderPages:` / `ZPLStringForPages:`) |
| `RDLCode` (in `MiniVB/`) | The report's `Code`: VB functions parsed and compiled for the same VM as expressions. `MiniVB/` is the subset of Visual Basic that RDL needs, not a Visual Basic: lexer, parsers, compiler, VM, runtime library and `RDLNumber`. GNUstep builds it with `-IMiniVB` |
| `RDLUpgrader` | 2003 → 2005 → 2008 → 2010 → 2016, one migration at a time (`RDLMigration<year>.m`), in place on read, the way SSRS upgrades an older report — so the model only knows one shape |
| `RDLChecker` / `RDLDataContract` | Static checking with no data bound, and the data shape a report needs, described in Objective-C terms |
| `RDLChartRenderer` | A chart as plain shapes, shared by both backends and the designer canvas |
| `RDLDataProvider` | The provider protocol, connect strings read and written, column-type inference, and `RDLDataBinder`. The document is the source's (`jsondoc=` / `jsondata=` …) and the query is the dataset's (`CommandText`); rows are never written into a dataset |
| `RDLJSONDataProvider` / `RDLXMLDataProvider` / `RDLCSVDataProvider` | One document format each |
| `RDLJSONPath` | JSONPath: names, indexes, wildcards, slices, unions, descent and filters, parsed into steps |
| `RDLZipArchive` | Minimal ZIP reader (central directory, raw inflate; refuses Zip64 and encryption) — the `.docx` container |
| `RDLDocxReader` | `word/document.xml` → format-neutral blocks. The only file that knows WordprocessingML |
| `RDLImporter` | Blocks → a positioned report: measured heights, tabs as positions, tables as data regions. See [docs/checking-and-importing.md](../docs/checking-and-importing.md) |

## Tests

See `../RDLKitTests/README.md`.

## Build

GNUstep: `make` in this directory, then `make` in `../RDLGen` or `../RDLDesigner`.

Xcode: open `../RDLKit.xcodeproj` (scheme **RDLKit**).
