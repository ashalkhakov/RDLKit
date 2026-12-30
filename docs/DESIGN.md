# Design

RDLKit's objects are designed by their responsibilities (Wirfs-Brock and
Wilkerson's Responsibility-Driven Design; Wirfs-Brock and McKean, *Object
Design: Roles, Responsibilities, and Collaborations*). Each responsibility,
something an object knows, does or decides, has one owner: the object that
holds the information it needs. Others ask that object; they do not work it
out again.

## Roles

| Role | Here |
|---|---|
| **Information holder** knows facts and answers questions about them | the report model (`RDLReport.h`: `RDLReport`, its items, datasets, parameters, styles, `RDLValue`), `RDLLength`, `RDLNumber`, `RDLStringTable`, `RDLParameterValues`, the laid-out pages (`RDLLaidOutPage` and its items), `RDLSelection`, `RDLChange` |
| **Structurer** keeps objects and the links between them | `RDLReport` (its bands, items and groups), `RDLTablixStructure`, `RDLPageGeometry`, `RDLEmbeddedImages` |
| **Service provider** does one kind of work on request | `RDLParser` and `RDLWriter`, `RDLUpgrader`, the expression language (`RDLExpression`, `RDLCode`, the compiler and machine), `RDLChecker`, `RDLDataContract`, the data providers (JSON, XML, CSV) and `RDLDataBinder`, the backends (PDF, HTML, ZPL), `RDLChartRenderer`, `RDLBarcodePattern`, `RDLDotBitmap`, `RDLImporter`, `RDLDocxReader`, `RDLRichTextCodec` |
| **Coordinator** runs a process by asking others, deciding little | `RDLGenerator`, `RDLLayoutEngine` and `RDLLayoutSession` (bind, evaluate, lay out, render), `RDLDataEvaluation`, `RDLSubreportLoader`, `RDLDocument`, `RDLEditingContext`, `RDLEditor` (every edit, as one undoable step) |
| **Controller** decides how a screen answers the user | `RDLReportDesigner`, `RDLReportViewController`, the window controllers, the navigators, inspectors and panels (`RDLRenderInputsEditor`, the sheet editors) |
| **Interfacer** turns objects into what a person sees, and back | `RDLView`, `RDLCanvasView`, `RDLCanvasRenderer`, `RDLCanvasInteraction`, `RDLInPlaceEditor`, `RDLOutlineDataSource`, `RDLParameterPrompts`, `RDLExpressionTextStorage`, `RDLInspectorFields` |

## Where a responsibility goes

- **What an object knows or can work out from what it holds** is a method of
  its class, in a category named for what it answers (`RDLReport
  (RDLItemLists)`): a report's items however deeply nested, a dataset's
  fields, an item's dataset in scope.
- **Making a new object** is its class's, or the object it belongs to:
  `-[RDLReport addNewDataSource]`, `-[RDLDataSet addNewField]`, never a
  screen's own `alloc] init]` with its fields set and a unique name worked
  out again. A name not yet taken is `-[RDLReport nextNameWithPrefix:]`'s.
- **Finding objects** is the class's, or the object they belong to:
  `-[RDLReport dataSetNamed:]`, `-[RDLReport allItemsIncludingNested]`.
- **Reading an expression** is the parser's: what a value reads (a field, an
  aggregate of one) is asked of its parsed form, never found by prefix,
  suffix or substring. Writing one is `RDLValue`'s constructors', never a
  format string at the call site.
- **A process across objects** (rendering, evaluating data sources before
  layout, loading subreports, an edit) is a coordinator's: it asks the
  objects and the services, and holds no facts of its own. Work that needs a
  render's values happens in a stage before layout (`RDLDataEvaluation`), and
  layout consumes a report whose data is settled.
- **A controller** asks the model and the coordinators and shows what they
  answer through an interfacer. It does not create domain objects field by
  field, pick a connection string apart, write a query the model answers, or
  decide what the model decides. Its view comes from a XIB.
- **A free C function** is only for what belongs to no object: a value's
  arithmetic (`RDLUnitsFromInches`), an enum's wire spelling
  (`RDLStringFromReportUnit`), or a drawing primitive. Units are
  `RDLUnits.h`'s constants.

## Cards

### Report (`RDLReport`)
- **Knows:** its bands, items, datasets, data sources, parameters and their
  layout, variables, code, embedded images, page, language.
- **Finds:** a dataset, data source, parameter or item by name; its items
  however deeply nested; where each parameter's prompt is placed.
- **Decides:** a name not yet taken for something new.
- **Does:** makes a new data source, dataset or parameter within itself.
- **Collaborates with:** `RDLParser` and `RDLWriter` (its file),
  `RDLUpgrader` (older schemas).

### Parameter layout (`RDLParameterLayout`)
- **Knows:** the prompt grid's columns and rows, and the cell each
  parameter was given (RDL 2016's `ReportParametersLayout`).
- **Answers:** the parameter in a cell; whether a row or column may go
  (only an empty one, never the last).
- **Does:** places every parameter it is given, those without a cell in the
  next free one; moves, renames and drops a parameter's cell; inserts and
  removes rows and columns.

### Dataset (`RDLDataSet`)
- **Knows:** its data source, its query, its fields, filters, its rows once
  bound.
- **Does:** makes a new field, a query field or a calculated one, named so
  it does not clash.

### Data source (`RDLDataSource`)
- **Knows:** its provider, its connection string and what it names: the
  document it reads, or the data kept in the report, and which of the two it
  reads.
- **Does:** points itself at a document, or at the data it keeps, keeping
  the other.

### Value (`RDLValue`)
- **Knows:** its source as written, its parsed expression, whether it is a
  literal.
- **Answers:** the field it reads, when it reads one; the aggregate and the
  field it summarises.
- **Shows itself:** as Report Builder's design surface does (`placeholder`):
  `[Field]`, `[@Parameter]`, `[&Global]`, `[Sum(Field)]`, otherwise `«Expr»`.
  A textbox shows its runs so on the canvas (`paragraphsAsDesigned`), and is
  edited as written (`paragraphsAsWritten`).
- **Is made by:** `+literal:`, `+expression:`, and the constructors for a
  field and an aggregate of one.

### String table (`RDLStringTable`)
- **Knows:** each localization's strings, the development language.
- **Decides:** which localization serves a reader, key by key.
- **Finds:** the text kept beside a report.
- **Does:** binds itself, for a reader, to the Strings dataset a report
  declares.

### Data evaluation (`RDLDataEvaluation`)
- **Does:** the stage before layout: works out the parameters, binds the
  report's text and every dataset that reads the parameters.
- **Collaborates with:** `RDLParameterValues`, `RDLDataBinder`,
  `RDLStringTable`.

### Subreport loader (`RDLSubreportLoader`)
- **Does:** finds, reads, parses and binds the definitions a report's
  subreports name, with their text for the render's reader; stops cycles and
  over-deep chains.

### Generator and layout engine (`RDLGenerator`, `RDLLayoutEngine`)
- **Does:** lays a report out into pages for an environment (reader, user,
  render format), and renders the pages through a backend. The engine is
  the entry point: each render is an `RDLLayoutSession`.
- **Collaborates with:** `RDLLayoutSession`, the backends,
  `RDLChartRenderer`, the expression language.

### Barcode pattern (`RDLBarcodePattern`)
- **Knows:** one text's dark and light modules in a symbology, quiet zone
  included.
- **Decides:** whether the symbology can say the text; how large a module is
  in a box, and which printer's dots it begins and ends on.
- **Collaborates with:** the vendored encoders (qrcodegen for QR codes,
  zint for Code 39, ITF-14, Data Matrix, Aztec and PDF417; Code 128 is its
  own); `RDLLaidOutBarcode`, which knows where on the page it is; and
  `RDLBarcodePainter` and the HTML backend, which fill what it answers.

### ZPL backend (`RDLZPLBackend`)
- **Knows:** the printer: its dots per inch, the fonts it has for a report's,
  and whether text is to be sent as graphics.
- **Decides:** for each laid-out item, whether the printer can draw it itself
  or is sent a graphic; what is black and what is white.
- **Collaborates with:** `RDLDotBitmap`, which holds a graphic's dots and
  writes them as a field; `RDLView`, which draws an item for one;
  `RDLBarcodePattern`, whose size and symbols the printer's code is given.

### Layout session (`RDLLayoutSession`)
- **Knows:** for one render, the report, the parameters as given and as
  worked out, the environment, the body's extent, the measuring scope,
  where each body item lands, and each tablix's rows once expanded (and
  which of them read the page's globals and so are laid out again per
  page).
- **Does:** plans the body, cuts it into pages and columns, and places each
  page's header, body and footer, putting the datasets' own rows back when
  it is done.
- **Collaborates with:** `RDLTextComparer` (Collation), row shaping
  (filters, sorts, groups: `RDLRowShaping.m`), resolving and measuring
  (`RDLLayoutResolving.m`, `RDLLayoutMeasuring.m`), tablix expansion
  (`RDLTablixExpansion.m`) and chart layout (`RDLChartLayout.m`), which
  share `RDLLayoutInternal.h`.

### Checker (`RDLChecker`)
- **Does:** checks a report without running it: names, arity, types,
  scopes, data sources, and keys of its text.

### Document (`RDLDocument`)
- **Knows:** the report, its file and where it was read from, the parameter
  values and the reader being tried out, the report's text.
- **Answers:** the parameters worked out, what a render is given (its
  environment), what a preview is rendered with, a path as the report names
  it.
- **Does:** binds its data, loads its subreports, exports and prints.
- **Collaborates with:** `RDLDataEvaluation`, `RDLSubreportLoader`,
  `RDLGenerator`, `RDLEditor`.

### Editor (`RDLEditor`)
- **Does:** every change to the report, each as one undoable step that
  posts an `RDLChange`.
- **Collaborates with:** `RDLDocument` (undo, change notes), the model's
  own makers.

### Editing context (`RDLEditingContext`)
- **Keeps:** one open report's editing session: its document, selection,
  zoom and editor, shared by the windows on it.

### Parameters pane (`RDLParameterLayoutPane`, `RDLParameterGridView`)
- **Interfacer:** the grid view draws a layout and turns a click, a drag or
  a menu into a cell and a request; the pane hands each request to the
  layout's own methods and sets the result through `RDLEditor`.

### Designer and viewer (`RDLReportDesigner`, `RDLReportViewController`)
- **Controllers:** lay out the panes and route commands; ask the document
  and the editor, never the model's rules themselves.
