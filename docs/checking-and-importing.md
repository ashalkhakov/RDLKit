# Checking a report, and importing a Word document

## Checking a report without running it

`RDLChecker` resolves and type-checks a report's expressions statically — no
data bound, nothing laid out. `RDLDataContract` describes the data the report
needs, so a caller can validate what it is about to supply.

```
rdlgen report.rdl --check      # diagnostics; non-zero exit on errors
rdlgen report.rdl --contract   # JSON: datasets, field types, parameters
rdlgen report.rdl -o out.rdl   # written back: 2016 grammar, unread parts kept
```

It works over a small type language rather than a flat set of scalars: a
dataset row is a **record** (field name → type), a dataset is a **table** of
those, a `LookupSet` result is a **set**, and every function has a **type** — so arity and result type are one
signature instead of two tables that can disagree, and "an aggregate takes a
value and optionally the name of a scope" is written once. `Unknown` is the top
type and never provokes a complaint, which is how the checker stays quiet about
the parts of RDL that really are dynamically typed: an undeclared field, a
parameter arriving as text, `+` meaning either addition or concatenation.

What it decides: whether a field exists in the dataset in scope, whether a
parameter or global is declared, whether a function exists and is given
arguments of the right count and type, whether an aggregate has rows to
summarise, and whether an expression parsed all the way to its end. Types are
checked only where the report declared them with `TypeName`, since an
undeclared field could hold anything and a false accusation is worse than a
missed one. Diagnostics carry a `rule` for filtering, and an RDL function this
kit has not implemented reads as a warning rather than as a typo.

The contract speaks Objective-C — `objcClass`, and the `objcType` a number
wraps — so a caller sees what to put in the dictionary rather than a .NET type
name. The report's own declaration comes along as `rdlType` for reference.

## Importing a Word document

`RDLImporter` scaffolds a report from a `.docx`, so the starting point can be a
document somebody already has. `RDLZipArchive` reads the container and
`RDLDocxReader` turns `word/document.xml` into format-neutral blocks; only that
reader knows any WordprocessingML.

The result is a scaffold, not a conversion. A document is a *flow* and a report
is *absolute boxes*, so the importer measures and places rather than reflowing —
and every rule below exists because a real template broke the obvious
alternative:

* **Heights are measured, never grown.** Textboxes are emitted `CanGrow=NO` at
  the height their text needs, measured at the body width *less the style's
  padding*. A wrong height is then visible and draggable instead of quietly
  reflowing the page.
* **Styles resolve Word's whole cascade** — `docDefaults`, the paragraph style
  and its `basedOn` chain, the character style, then inline `w:rPr` — because
  RDL has no stylesheet to inherit from, so the effective style has to be
  settled while the document is still a document. Without it most text arrives
  with no font at all.
* **Tabs become positions.** Text after a tab is its own textbox at the stop the
  tab reaches; padding tabs produce nothing; a right or decimal stop becomes a
  right-aligned box ending there.
* **Multi-column sections** divide the body width and fill left to right, which
  is all a report can express anyway.
* **A one-row table is layout** — an address block, a totals box — and keeps its
  literal cells. A table with more rows becomes a data region: the first row is
  the heading, the rest make way for one bound row.
* **Every tablix names a dataset of its own**, empty when there is nothing to
  declare, so no data region silently borrows another table's fields.
* **Field names** come from Latin headings (`Price (EUR)` → `PriceEur`) and are
  `Column1..N` otherwise, never transliterated: the name is what has to be typed
  when data is bound, so a wrong guess costs more than an honest `ColumnN`. All
  are typed `String`, since the import cannot tell a quantity from a part number.
* **`{placeholder}`** becomes `=First(Fields!name.Value, "Data")` — outside a
  data region a bare `Fields!` reference has no scope. `«…»` and `<<…>>` stay
  literal: punctuation and prompts, not fields.
* **Pictures** embed into the report rather than referencing a path on the
  machine that imported them. A wide, thin shape becomes a line — that is how
  Word draws a rule — and any other shape is left out and named in the notes.

Import returns those notes alongside the report, and the designer's New Report
wizard shows them before anything is committed to. `RDLKitTests/Fixtures/`
holds three synthetic Word documents that exercise all of the above.
