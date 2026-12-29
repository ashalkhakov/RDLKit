# What RDLKit supports of RDL

The object model follows MS-RDL 2016/01. Older documents (2003, 2005, 2008, 2010) are upgraded into that grammar on read by `RDLUpgrader`, the way SSRS upgrades an older report.

## Supported RDL subset

* **Report items**
  * Textbox (multi-Paragraph/TextRun, CanGrow, CanShrink — sized by measuring the text in the fonts it is drawn in; what is directly below a shrinking box moves up — paragraph LeftIndent, RightIndent, HangingIndent, SpaceBefore and SpaceAfter, numbered and bulleted lists by ListStyle and ListLevel, styles — on runs and paragraphs as well, where any of them may be an expression — and each run's own Label, ToolTip and Hyperlink, the last two as a title and a link in HTML; MarkupType=HTML for a small subset — b, strong, i, em, u, s, strike, font (color, face, size 1–7), a, h1–h6, p, div, br, ul, ol, li and the common entities — with any other tag, and CSS `style` attributes, ignored and their text kept)
  * Line (horizontal / vertical / sloped, dash styles)
  * Rectangle (a container: what grows inside it pushes down what is below, and it may hold a Tablix)
  * Image (`Source` Embedded, External -- beside the report, or by URL when remote documents are allowed -- or Database bytes with their `MIMEType`, such as `=Convert.FromBase64String(Fields!Logo.Value)`; `Sizing` Fit/FitProportional/Clip and AutoSize, which sizes the box to the image and moves what is below it; report-level `EmbeddedImages`)
  * Chart (Column/Bar/Line/Pie: first series, category group, data point), read and written in the spec's vocabulary — `Shape`/`Pie`, `Scatter`/`Bubble`, axis `Visible`/`Interval`, `ChartMajorTickMarks`, grid lines `Enabled` — so Report Builder's charts draw as designed and this kit's charts validate; data labels on every chart type, on the data point or the whole series, saying their `Label` with the chart keywords (`#VALY`, `#VALX`, `#SERIESNAME`, `#AXISLABEL`, `#INDEX`, `#PERCENT`, `#TOTAL`, `#LEGENDTEXT`, `#AVG`, `#MIN`, `#MAX`, `#FIRST`, each with an optional `{format}`) or their value in their `Format`, placed by `Position` (a pie's `Outside` beyond the slice) in their font size, colour and weight; a legend at any of the 12 `Position`s (top right by default), its items in a `Layout` of rows or columns, in its `Style`'s font with its box's background and border; a title on any side by its `Position`, turned on the left and right, in its `Style`; axis labels in their axis' `Style` — a value axis' numbers in its `Format` — and axis titles in theirs, at the `Near`, `Center` or `Far` end of their axis; chart text in its font family and slant in both backends; colours from the chart's `Palette` — all 16 names, the named ones in Microsoft's own colours (Default and the Pacific palettes, whose colours are not published, in this kit's own), a pie's slices one each from it, `Custom` taking `ChartCustomPaletteColors` — with a series' `Style` `Color` over the palette and a data point's `Color`, worked out for each point, over that; each axis' major and minor grid lines (the category axis' too) and tick marks — `Inside`, `Outside` or `Cross`, at their `Length` — each at its own `Interval`, grid lines in their `Style`'s border colour, labels `LabelInterval` apart, and `Margin` (a line on an axis without one runs from end to end; bars always keep theirs); markers in their `Type`'s shape — `Auto` a different one for each series — at their `Size` in their `Color`; scatter points at their `X` on a scale of numbers, and bubbles as big as their `Size`; a series plotted against the value axis its `ValueAxisName` names, on that axis' own scale, drawn on the side its `Location` says; a chart with no rows saying its `ChartNoDataMessage` instead; stepped and smooth lines; and nested category and series groups, a category or series for each inner group within each outer one, the outer categories labelled in a row of their own, and each group's categories or series in the order its member's `SortExpressions` say; and range, range column and bar, stock and candlestick charts from each point's high, low, open and close; and funnels and pyramids, a band for each category as tall as its share; and polar and radar charts, the categories round a circle clockwise from twelve o'clock on rings of the value axis
  * QR, Data Matrix, Aztec and PDF417 codes and Code 128, Code 39 and ITF-14 bar codes: a `CustomReportItem` of `Type` `QrCode`, `DataMatrix`, `AztecCode`, `Pdf417`, `BarCode128`, `BarCode39` or `ITF-14`, as Majorsilence Reporting writes them (see Codes below)
  * Tablix — including `HideDuplicates` (per group or dataset, shown again on each page), `ColSpan` across dynamic column groups, `GroupsBeforeRowHeaders`, right-to-left `LayoutDirection`, the full `TablixCorner` grid (a cell over each row-header column, beside each column-header tier, with `RowSpan`/`ColSpan`), and the tablix's own `Style` background and border, boxed on each page it spans or left open along the break with `OmitBorderOnPageBreak`
  * List (mapped onto Tablix)
* **Styles**
  * fonts (weight/style/size/family)
  * color and background — named colours, `#rrggbb`, `#rgb` and `#aarrggbb` (alpha first, as RDL writes it)
  * background gradients (`BackgroundGradientType` with `BackgroundGradientEndColor`: across, down, diagonal, and from the centre or a centre line)
  * background images (`BackgroundImage` embedded, external or from data, tiled, placed once at a `Position`, stretched to fit, or clipped)
  * per-side borders in every style (`Double`, `Groove`, `Ridge`, `Inset`, `Outset` included), padding
  * TextAlign
  * VerticalAlign
  * TextDecoration, `Overline` included
  * `LineHeight`
  * `TextEffect` (`Shadow` in `ShadowColor` at `ShadowOffset`, `Emboss`, `Embed`, `Frame`) and `UnicodeBiDi` (HTML)
  * `Direction` (right-to-left text) and `WritingMode` (`Vertical` and `Rotate270` text turned in its box; the 2005 `lr-tb`/`tb-rl`/`rl-tb` values are upgraded)
  * `Language` (per item; see Localization)
  * conditional formatting: any style property may be an `=` expression
* **Behavior**
  * `Visibility/Hidden` (static or expression) on items, tablixes and tablix members — decided per group instance and per detail row, with aggregates over that instance's rows
  * `HideIfNoRows`, decided by whether the groups beside the member have anything to show
  * `SortExpressions` and `Filters` on groups (in each instance's own scope, so a group can sort by its total) and on the Details member
  * `ActionInfo/Hyperlink` (HTML `<a>`)
  * `ZIndex`
  * `PageBreak` — `BreakLocation` `Start`, `End`, `StartAndEnd` and `Between` on items, tablixes and groups, `Disabled`, `ResetPageNumber`, and `PageName` → `Globals!PageName`
  * `KeepTogether` on body items, groups and tablixes (measured after rows grow), and `KeepWithGroup` — a header stays with the row below it, a total with the row above it
  * `RepeatOnNewPage`, with room left for the repeated header on each continuation page
  * a tablix row taller than a page split across pages between two lines of its text, going on under the repeated header rows
  * subreports that run on past the page they start on
  * body content cut at the body band, so nothing is drawn over the page header or footer
  * `NoRowsMessage`
  * Body `Style` (the body's background), and `Page/Style` painted on every page inside its margins, behind the page header, body and footer
  * `Page/Columns` and `ColumnSpacing`: a PDF page lays the body out in that many columns, each as wide as the report, flowing on from one to the next (HTML keeps one column, as SSRS's interactive renderers do)
  * `ConsumeContainerWhitespace`: a body or rectangle whose contents grow keeps the space below them, as SSRS does by default, or gives it up when the report says so
  * crosstab pivot via dynamic `TablixColumnHierarchy` groups (nested groups render tiered, spanning column headers)
  * horizontal pagination of wide tablixes with `RepeatRowHeaders`
* **Data**
  * JSON documents, selected with a JSONPath subset (`$.Movie[*]`, `$..Order`, `$['a'][0]`)
  * XML documents, selected with an XPath
  * CSV and fixed-width text, with or without headers, any delimiter
  * documents beside the report (`jsondoc=`, `xmldoc=`, `data.csv`) or carried in it (`jsondata=`, `xmldata=`)
  * a dataset is a query into a data source -- MS-RDL's `Query/CommandText` holds the query and never the data
  * calculated fields (`Field/Value`)
  * dataset-level `Filters`
  * group/sort/filter on tablix members
* **Units**
  * measurements read in any RDL unit (`in`, `cm`, `mm`, `pt`, `pc`, `px`)
  * `rd:ReportUnitType` remembered, shown and written back, so a metric document stays metric
  * the designer's boxes, labels and rulers follow it
* **Localization**
  * report `Language`, static (`en-US`) or an expression (`=User!Language`, `=Parameters!Culture.Value`)
  * per-item `Style/Language`, which overrides it for that item and everything inside it
  * numbers, currency and dates formatted in that culture (`Format`, `FormatCurrency`, `FormatNumber`, `FormatPercent`, `FormatDateTime`, `Style/Format`, and values with no format at all), as .NET Framework writes them: every standard and custom number format (`N2`, `X8`, `#,##0.00;(#,##0.00);zero`, `0.0%`, `0.00E+00`), every standard and custom date format (`D`, `g`, `dddd, MMMM d`, `HH:mm:ss.fff`), and VB's named formats and `TriState` arguments; a value a format cannot take is `#Error`
  * `User!Language` — the reader's culture, passed in per render
* **Parameters**, worked out once per render as a report server works them out (`RDLParameterValues`)
  * each value in its String/Integer/Float/Boolean/DateTime type
  * `Nullable` and `AllowBlank` enforced; `Hidden`; a parameter with no `Prompt` is read-only
  * `MultiValue` (arrays, `Parameters!P.Count`, `Parameters!P.IsMultiValue`, `Join`)
  * `ValidValues` written or read from a dataset (`DataSetReference`, with its `LabelField`), through the dataset's filters -- which may read an earlier parameter, so one list cascades from another
  * defaults written (incl. `=` expressions, which read only the parameters declared before them) or read from a dataset; a default with a value that is not valid is dropped, as MS-RDL says
  * what is wrong said as a report server says it; `rdlgen` refuses to render, and the designer to export, a report with such a parameter. `rdlgen -p Name=a -p Name=b` gives a `MultiValue` parameter both values, and `-p Name:isnull=true` gives Nothing
* **Expressions**: a subset of Visual Basic needed for report calculations
  * basic arithmetic and logical operators
  * ~90 builtin functions
  * .NET members: a value's own (`Fields!Name.Value.Substring(0, 3)`, `Fields!When.Value.AddDays(1).Year`, `.ToString("N2")`), and the shared members of `Math`, `Convert`, `String` (`String.Format` with `{0,8:N2}` items) and the Visual Basic runtime's `Financial`
  * Visual Basic's numeric types — `Short`, `Integer`, `Long`, `Decimal` (exact), `Single`, `Double` — with every literal form (`7L`, `1.25D`, `&HFF`, `#1/31/2020#`) and VB's operator rules: widening, `\` and `Mod`, bitwise `And`/`Or`/`Xor`, `+` joining only text; conversions (`CInt`, `CByte`, `CDec`, `CULng`, `Convert.ToInt32`, …) in the type they name; field values in the type their `TypeName` declares, parameters in theirs, `Sum` in its values' type (exact for `Decimal`) and the counts as `Integer`s, the report code's variables in their `As` types, and `Math`'s members (`Round` with `MidpointRounding`, `Floor`, `Sign`, `Max`, …) in the type their .NET overload gives; where VB throws — overflow, division by zero, a conversion out of range, text that is not a number or not a date — the value is `#Error`
  * Visual Basic's semantics, as SSRS compiles expressions: text compares ordinally (`Like` with `[a-z]` and `[!…]`, `InStr`, `InStrRev`, `Replace` with `CompareMethod.Text`, `Lookup` keys); conditions read as `CBool` reads them; `IIf`, `Switch` and `Choose` work out every argument; typed Boolean, DateTime and String fields; VB.NET's `DateDiff`, `DatePart` (with week-of-year rules), `DateAdd`, `Weekday`, `WeekdayName` and `MonthName` with a first day of the week and the culture's names; `RowNumber` in the scope it names, `RunningValue` over every aggregate, and aggregates over no values as Nothing
  * Report Builder's function library: VB's text, date, inspection and conversion functions (`StrComp`, `StrConv`, `LSet`, `Filter`, `TimeValue`, `DateString`, `IsArray`, `Str`, …), `Math`'s and `Financial`'s members by name alone (`Truncate`, `Atan2`, `Pmt`, `NPV`, `IRR`, `MIRR`, …), and `#Error` for a function SSRS does not have; `Globals!RenderFormat.Name` and `.IsInteractive` (`PDF`, `HTML5`, `RPL` in the preview) and `User!UserID` from an `RDLRenderEnvironment` the host passes in
  * the report's `Code`, kept on save and run in a small subset of Visual Basic — `Function`/`Sub`, `Dim`, `If`/`ElseIf`, `Select Case`, `For`/`For Each`/`While`/`Do` loops, `Return`, calls between its functions — as `Code.Name(...)`
  * aggregates (`Sum`, `Avg`, `Min`, `Max`, `Count`, `CountDistinct`, `CountRows`, `First`, `Last`, `StDev`, `StDevP`, `Var`, `VarP`, `Aggregate`, `RunningValue`) with group/dataset scopes, and the `Recursive` flag over a recursive group's subtree
  * `Lookup`/`LookupSet`/`MultiLookup`
  * `Globals!` (incl. sectioned `PageNumber`/`TotalPages`, `OverallPageNumber`/`OverallTotalPages`, `PageName`)
  * `User!`
  * `Parameters!`
  * `Variables!` — report `Variables`, worked out once, and group `Variables`, worked out for each instance of the group
* **Subreports**: `Subreport` with `Parameters` (`Value`, `Omit`) and `NoRowsMessage` — one report rendered inside another, its `ReportName` resolved beside the report that names it (`RDLSubreportLoader`), which is how master-detail is written in RDL

Not supported yet:
* `Style/BackgroundHatchType` (hatch patterns): not read, so an item that asks for one shows its plain background
* Gauge/Map
* Toggle/InteractiveSort/DocumentMap
* Drillthrough/BookmarkLink actions

Skipped elements are reported in `report.warnings` instead of dropped silently.
What the reader does not read is kept and written back where it was on save --
authoring metadata, `rd:` designer state, custom
properties and the rest -- following the report as it is edited: a deleted item
takes its pieces with it, and a setting the kit writes itself replaces the kept
one.

## Codes

A QR, matrix or bar code is a `CustomReportItem` whose custom property `Code`
(`ITF14` for an ITF-14) is its text, a value or an expression:

```xml
<CustomReportItem Name="Place">
  <Type>QrCode</Type>
  <Top>0.1in</Top><Left>0.1in</Left><Width>1.2in</Width><Height>1.2in</Height>
  <CustomProperties>
    <CustomProperty><Name>Code</Name><Value>=Fields!Code.Value</Value></CustomProperty>
    <CustomProperty><Name>Resolution</Name><Value>203</Value></CustomProperty>
  </CustomProperties>
</CustomReportItem>
```

`Type` is one of:

| `Type` | Says | Notes |
|---|---|---|
| `QrCode` | any text | error correction M or better |
| `DataMatrix` | any text | square, ECC 200 |
| `AztecCode` | any text | 23% error correction and 3 codewords |
| `Pdf417` | any text | error correction by length; rows three modules tall |
| `BarCode128` | printable ASCII | runs of digits are packed two to a symbol |
| `BarCode39` | capitals, digits, space and `-.$/+%` | no check digit |
| `ITF-14` | 13 digits, or 14 with a right check digit | without bearer bars |

A matrix code's text goes as Latin-1, or as UTF-8 with its ECI where Latin-1
cannot hold it. Other types open as placeholders, as do these without their
text property. The code is drawn as filled
shapes, never as an image, in the item's `Color`, as large as the box holds with
its quiet zone inside it.

`Resolution` is this kit's own: the printer's dots per inch. Each module is then
a whole number of dots and begins on one, counted from the page's top left, so
a label printer prints it sharp. Give the page the label's size and print it
unscaled. A box should hold at least two dots a module (at 203 dpi, 0.29in for the
smallest QR code); one that does not hold even one dot is filled without snapping.
A text the type cannot say is said on the page in the code's place.

The designer inserts codes (Add Element › Barcode, a QR code to start with) and edits their kind, text and `Resolution` in the inspector. On the canvas a code of fixed text is drawn as it will print; one whose text is an expression is a placeholder naming it (`QrCode: [@Place]`), since a code of the expression itself would scan as the wrong text.

## Label printers (ZPL)

The `ZPL` backend (`RDLZPLBackend`) writes ZPL II, a label (`^XA` to `^XZ`) for
each page. Give the page the label's size and no margins:

```
rdlgen label.rdl -o label.zpl --dpi 300 --printer-font "Arial=E:ARIAL.TTF"
```

The printer draws what it has a command for, which is small to send and sharp:

| In the report | In ZPL |
|---|---|
| Text | `^A`, a field for each line the layout broke it into, placed on its baseline |
| Fills, borders, level and upright lines | `^GB` |
| `QrCode`, `BarCode128`, `BarCode39`, `ITF-14` | `^BQ`, `^BC`, `^B3`, `^B2`, as large and in the same place as in the PDF |
| `DataMatrix`, `AztecCode`, `Pdf417` | `^GFA` graphics of the PDF's code, since a printer would choose their size itself |
| Images, charts, sloped lines, gradients, background images | `^GFA` graphics, shades scattered as dots |

**Resolution** is the backend's `dotsPerInch` (`--dpi`), 203 unless told. A code's
module is a whole number of its dots, whether or not the report says a `Resolution`.

**Fonts.** `printerFonts` (`--printer-font`) says which of the printer's fonts
stands for one of the report's, by its file on the printer or a resident font's
letter; a bold or italic is named with its style (`Arial Bold`). A family with
none is set in font 0, which every printer has: it is condensed and always bold,
so a regular and a bold look the same. Text font 0 cannot say is sent as a
graphic in the report's own font, a textbox at a time: scripts outside Western
European (Cyrillic among them), italics, underlines and text effects.
`textAsGraphics` (`--text-as-graphics`) sends all text so. The report is laid
out with this machine's fonts in every case.

**Black and white.** A fill is black where it is darker than middle grey, and
otherwise white. Text and rules in any colour that shows on their ground print
solid; text in its ground's own colour is left out.

`Globals!RenderFormat.Name` is `ZPL`, so a report can hide what a label does not
need. Page columns are laid out, for labels side by side on a roll. The text a
code says is not printed under it: add a textbox. Darkness, speed and the number
of copies are left to the printer's settings.

## Charts

`RDLChart` models the MS-RDL 2008/2010 chart — category and series
hierarchies, a series collection, chart areas with axes, legends, titles and a
palette. Column, Bar, Line, Area, Pie, Doughnut, Scatter and Bubble; Plain,
Stacked, PercentStacked and Exploded.

`RDLChartRenderer` turns a laid-out chart into a list of plain shapes, and the
PDF backend, the HTML backend and the designer canvas all paint that one plan
— so the canvas shows the chart that gets exported rather than a placeholder.

## Recursive hierarchies

A group with a `Group/Parent` expression nests the dataset by matching a row's
parent key to another row's group key — an org chart, a bill of materials, a
threaded discussion, all from one flat table. Rows come out depth first, parents
before children.

`Level()` inside such a group is the depth in the tree rather than the nesting
of the scopes, which is what a report indents by; and an aggregate marked
`Recursive` covers the node's whole subtree, so a manager's total is the
manager's team rather than the manager's own row:

```
=Sum(Fields!Pay.Value, "Emp", Recursive)
```

Two things a real dataset always contains are kept rather than dropped: a row
whose parent matches nothing (an orphan, usually a filtered-out parent) becomes
a root, and a parent chain that loops is broken instead of hanging. Losing rows
silently would be the worse failure.

`FixedColumnHeaders`, `FixedRowHeaders` and `TablixMember/FixedData` are parsed,
modelled and written back, so a report round-trips without losing them. Neither
paginated backend acts on one: they freeze headers while a region is *scrolled*,
which the PDF backend has no notion of and the HTML backend — absolutely
positioned inside a fixed page — cannot express. `RepeatOnNewPage` is the
paginated equivalent, and that does apply.

## Units

Geometry is inches everywhere inside the kit -- RDL's own default, and what
every laid-out coordinate is in -- but a measurement in a file may be written
in any unit RDL allows, and all of them are read.

Which unit an author works in is a property of the document, kept where Report
Builder keeps it:

```objc
report.unit = RDLReportUnitCentimeter;   // rd:ReportUnitType
```

A report read as metric is written back as metric (`5.08cm`, not `2in`), and
the designer's measurement boxes, their labels and the rulers are all in that
unit; the Units popup in the report inspector switches it. Nothing about the
report's geometry changes -- 2in and 5.08cm are the same width, and everything
downstream still measures in inches.

## Localization

A report's `Language` decides how its numbers, currency and dates are written.
It is a culture code, or an expression:

```objc
report.language = [RDLValue valueWithSource:@"de-DE"];          // always German
report.language = [RDLValue valueWithSource:@"=User!Language"]; // whoever is reading
report.language = [RDLValue valueWithSource:@"=Parameters!Culture.Value"];
```

A single item may say it differently, which is what `Style/Language` is for --
an amount always in euros, say, in a report otherwise written in English:

```objc
textbox.style.language = @"de-DE";
```

An item's `Language` applies to it and to everything inside it, so setting it
on a rectangle or a tablix cell localizes what it contains.

`User!Language` is the culture of whoever is reading, which is what a report
following its reader is written in. It is passed in per render, and defaults to
the machine's own -- the fallback RDL itself describes for a report that names
no `Language`:

```objc
[RDLGenerator renderReport:report parameters:params usingBackend:backend userLanguage:@"fr-FR"];
```

```sh
rdlgen report.rdl -o out.pdf --language fr-FR
```

A `Language` that is not a culture this machine knows is reported by the
checker (`unknown-language`) rather than silently formatting as English.

A style's `Calendar` writes dates in that calendar -- `Hebrew`, `Hijri`,
`Japanese`, `Korean`, `Taiwan`, `ThaiBuddhist` or a Gregorian variant -- and
its `NumeralVariant` writes digits as the `NumeralLanguage` (or the
`Language`) would: 2 ASCII, 3 the script's own (Arabic, Devanagari, Thai and
the other cultures MS-RDL lists), 4 ideographic and 6 wide for Chinese,
Japanese and Korean. Variants 5 and 7, whose digits MS-RDL does not give, are
kept but written as 1.

### Localized text

RDL has no way of its own to write localized *labels*. SSRS reports use a custom
assembly or a lookup table for them, and RDLKit supports the lookup table, so a
report here stays standard RDL. The report declares a dataset named `Strings`
with the fields `Key` and `Value`, and looks its text up there:

```
=Lookup("Title", Fields!Key.Value, Fields!Value.Value, "Strings")
```

The text is kept the way an app keeps its own, in
`<language>.lproj/<Table>.strings` files. `RDLStringTable` reads them from a
folder or a bundle. Given to a render, it is bound to that dataset for the
reader's `User!Language`, before anything else is evaluated. Each key is
looked up in the reader's language (`fr-CA`), then its parent (`fr`), then
`Base`, then the development language, so a translation that lacks a string
falls back for that string alone:

```objc
RDLRenderEnvironment *environment = [[RDLRenderEnvironment alloc] init];
environment.userLanguage = @"fr-CA";
environment.stringTable = [RDLStringTable stringTableNamed:@"Localizable"
                                                  inBundle:[NSBundle mainBundle]
                                                     error:&error];
[[[RDLDataEvaluation alloc] initWithReport:report binder:binder]
    evaluateWithParameters:params environment:environment];
NSData *pdf = [RDLGenerator renderReport:report parameters:params
                            usingBackend:backend environment:environment];
```

```sh
rdlgen report.rdl -o out.pdf --language fr-CA --strings Resources [--strings-table Localizable]
```

Without `--strings`, rdlgen reads the text kept beside the report:
`<language>.lproj/<Report>.strings`, named as the report's file is
(`Invoice.rdl`, `Invoice.strings`), else `Localizable.strings`
(`+[RDLStringTable stringTableForReportAtURL:]`). The designer finds it there
too. A host embedding the designer sets the document's `stringTable` to its
own instead.

In the designer:

- **Parameters and Data** has a *Reader* section. Its *Language* is the
  reader the preview and an export are rendered for: what `User!Language`
  answers, and the language the text is read in. It offers the languages the
  text is kept in; empty means this Mac's.
- The expression editor's **Localized Text** category lists the text's keys,
  with each key's text, and inserts the `Lookup`.
- **Problems** warns (`missing-text`) about a `Lookup` into `Strings` by a key
  that the text lacks in its development language. `rdlgen --check` gives the
  same warning.

A subreport that declares its own `Strings` dataset reads its text for the
same reader. That is the text kept beside its own file when it has some, which
is also what it reads when opened on its own; otherwise it gets the render's
table (`RDLSubreportLoader.environment`).

On a report server, the same report gets its `Strings` dataset from its own
data source instead.

## Fonts and layout across platforms

Layout is measured with the fonts installed on the machine doing the measuring.
A report names whatever its author had — Arial, Times New Roman, Calibri — and
where that font is absent RDLKit falls back through the user font, the system
font and Helvetica rather than carrying nothing.

So a report does **not** paginate identically everywhere. The same file laid out
on macOS, on Windows and on a bare Linux box will break lines and fill boxes
slightly differently, because DejaVu Sans is not Arial. Every cross-platform
report tool faces this and there are only two honest answers: install the named
fonts on every machine that renders (on Debian and Ubuntu the `ttf-mscorefonts-installer`
package does it), or accept that sizing differs and design with a little slack.

One case deserves particular care. The `.docx` importer *measures* text and
emits fixed heights with `CanGrow = NO`, so a scaffold made on one machine
carries that machine's font metrics. Importing on a Mac and rendering on a Linux
server with different fonts can clip a box that fitted when it was made. Either
render where you import, install the same fonts on both, or turn `CanGrow` back
on for the boxes that matter.

## RDL coverage

[`RDL-COVERAGE.md`](../RDL-COVERAGE.md) scores the parser against 86 real report definitions from the
Majorsilence Reporting project, imported under `Examples/majorsilence/`. They
are all RDL 2005 or older; `RDLUpgrader` rewrites them into the 2016 grammar on
read, the way SSRS upgrades an older report, so the object model only ever has
to know one shape. 79 of the 86 now parse and lay out; the 7 that do not are
honest refusals naming a report item we have not implemented. Re-score with
`.tools/rdl-coverage.sh`.
