# Data: binding rows and data sources

## Binding data

`RDLDataSet.rows` takes an `NSArray` of either `NSDictionary` keyed by field
name **or any object that answers to key-value coding** — so a host
application can hand over the model objects it already has instead of
converting them to dictionaries first. Dictionary keys match without regard to
case, the way RDL matches field names; a KVC object is asked only for keys it
actually has, so a field it lacks reads as empty rather than raising. See
`RDLRowValue`.

Working out *how* a row spells a field is the expensive half — a differently
cased dictionary key costs a linear scan, and a KVC object costs two selector
lookups plus a string to build. Measured at three to five times the lookup it
enables, and the KVC case that needs the retry is the common one, since RDL
field names are capitalised and Objective-C properties are not. So each field
node in an expression memoises the spelling per row class: resolved once,
fetched per row. All three shapes then cost the same. The memo re-resolves when
the row class changes, and when a cached key misses on a dictionary, so rows
need not all be alike.

## Data sources

RDLKit is a local report viewer, so a data source is a document: a file beside
the report, or content the report carries. There are no database providers and
no shared data source references here -- those belong to a report server, which
is a different application.

The split is MS-RDL's, and it is worth stating plainly because it decides where
everything lives: **the data belongs to the data source** -- the document it
names, or the one carried in its connect string -- and **the dataset holds only
the query into it**. `Query/CommandText` is "the query to execute to obtain data
for a DataSet"; a dataset with no data source is a table that will be empty
wherever the report is opened, so `RDLChecker` reports one (`no-data-source`)
and the designer will not make one. Rows handed to a dataset in code
(`bindJSONString:`, `rdlgen -d`) are a run-time binding: they render, and they
are not written to the file.

So the order of work is Report Builder's: a data source, then the datasets that
query it. A new report starts with neither, and nothing is invented on its
behalf -- a report that declares no source has none, in the model and in the
file.

```xml
<DataSource Name="Files">
  <ConnectionProperties>
    <DataProvider>JSON</DataProvider>
    <ConnectString>jsondoc=orders.json</ConnectString>
  </ConnectionProperties>
</DataSource>
<DataSet Name="Orders">
  <Query><DataSourceName>Files</DataSourceName>
         <CommandText>$.Order[*]</CommandText></Query>
</DataSet>
```

| Provider | Connect string | Query |
| --- | --- | --- |
| `JSON` | `jsondoc=orders.json`, `jsondata={…}` | JSONPath: `$.Order[*]`, `$..Line`, `$['a'][0]` |
| `XML` | `xmldoc=orders.xml`, `xmldata=<Orders>…` | XPath: `//Order` |
| `CSV` | `stock.csv;HasHeaders=true;Delimiter=Tab` | — (the file is the rows) |
| `Text` | as `CSV`, which is how Report Builder writes a delimited-text source | — |

`RDLJSONPath` is a module of its own, with the set the mainstream
implementations agree on:

| | |
| --- | --- |
| `$` | the document |
| `.name` `['name']` | a member, quoted when it has dots or spaces |
| `[2]` `[-1]` | an element, counted from the end when negative |
| `[*]` `.*` | every element or member |
| `[1:3]` `[:2]` `[::2]` `[::-1]` | a slice, with an optional step |
| `[0,2]` `['a','b']` | a union |
| `..name` `..*` | every match at any depth |
| `[?(@.isbn)]` | the ones that have it |
| `[?(@.price < 10 && @.category == 'fiction')]` | comparisons, `&&`, `\|\|`, `!` |

Script expressions (`[(@.length-1)]`) and functions are not supported, and a
path using one is refused with a reason rather than silently selecting the
wrong nodes -- the failure that matters here, because the report still renders.
Selections that cross object members come back in an unspecified order: an
NSDictionary has no member order. `RDLJSONPathTests` checks all of this against
the store document from Goessner's original article, which is what the
cross-implementation comparisons use.

Reading a document types its columns: a dataset that declares no fields
discovers both names and types, and one that names its fields without saying
what they hold has the missing types filled in — a type the report *did* state
is its own and is left alone. JSON says what its values are, so: a number is Integer or
Float, `true` is Boolean, and a string written the ISO way is DateTime. A
column holding two kinds of thing is String, and one holding only nulls or
nested rows stays untyped. Text formats carry no types and none are guessed for
them -- a CSV column of `007` is a string, not seven.

CSV also reads fixed-width files (`stock.txt;Widths=10,20,8`), and without
headers the columns are `Column1`, `Column2`, … A JSON object or a repeated XML
element inside a row stays a list of rows, which is what a nested region reads;
CSV is flat and has nothing of the kind.

A connect string is read and written the way .NET's `DbConnectionStringBuilder`
reads and writes one: a value that starts with `"` or `'` runs to its closing
quote, the quote doubled inside it, and may hold `;` -- inline data with one in
it is written `jsondata='{"Note":"one; two"}'` -- `==` in a key is `=`, and any
other value runs to the next `;` as written, so `jsondata={"A":"x"}` needs no
quotes.

A `ConnectString` or `CommandText` may be an expression, and a dataset's
`QueryParameters` always are, reading the report's parameters. Those datasets
are bound by a stage of their own that runs before layout, `RDLDataEvaluation`:
it works out the parameters and binds each such dataset for their values -- one a
parameter's valid values come from just before that parameter, so a list can
cascade through a query:

```xml
<CommandText>="$.Rows[?(@.Region=='" &amp; Parameters!Region.Value &amp; "')]"</CommandText>
```

Query parameter values go to the data source with the query: an `http(s)`
document gets them as its URL's query string, as SSRS's XML data extension gives
them to a web source. `rdlgen` runs the stage before rendering, and the designer
whenever data is read or a parameter's value is given.

How a dataset's text compares where its data is processed -- its filters, and its
regions' filters, sorts and groups -- is the dataset's own: `CaseSensitivity`,
`AccentSensitivity`, `WidthSensitivity` and `KanatypeSensitivity` are `Auto`
unless the report says otherwise, which for a document means `False`, so
"apple" and "Apple" are one group and "résumé" equals "resume". `Collation` names
the SQL Server collation whose locale orders the text (`Finnish_Swedish_100`
puts "ä" after "z"); without one it is the report's `Language`.

A dataset links to its source the way the file does -- by name -- with the
resolved object beside it:

```objc
ds.dataSourceName          // "Manifest", what the file carries
ds.dataSource              // the RDLDataSource itself, weak, or nil
[report resolveDataSources];   // fills the pointers in; parsing and binding do it for you
```

The name is the record and the pointer is the convenience: setting the pointer
sets the name, and setting the name to something else drops the pointer, so
nothing ever holds one that disagrees with what will be written. That is also
what lets a dataset survive being copied into another document, a removal that
is undone, and a file naming a source it does not have -- the checker reports
that last one as `unknown-data-source`.

Binding happens through `RDLDataBinder`, one per bind:

```objc
RDLDataBinder *binder = [[RDLDataBinder alloc] initWithBaseURL:reportDirectory];
[binder bindReport:report error:&err];   // every dataset whose source it can read
for (NSString *note in binder.notes)     // and what it could not, with the reason
  NSLog(@"%@", note);
```

Relative documents resolve against `baseURL` -- the report's own folder. A
document at `http(s)://` is **not** fetched unless the host sets
`allowsRemoteDocuments`, because a report is a document that may have arrived
from anywhere; `rdlgen --allow-remote` is how the command line says so. Rows
supplied in code, and datasets whose provider this kit does not implement, are
left untouched.

The designer keeps the two apart, the way RDL does. **Data sources** are listed
above the datasets, and choosing one shows it in the centre: what kind of
document it is, whether it is a file beside the report or content carried in
it, and whatever that kind needs -- for delimited text, whether the first row
names the columns and what separates them. The connect string is written from
those answers rather than typed; the pane shows the line it will write.

A **dataset** then names one of those sources and says which part of the
document its rows are, and its **Load** button reads it then and there, so the
fields it discovers are the ones the expression editor offers. Renaming a
source carries the datasets that read from it.

Report **parameters** have a navigator of their own beside those two, with add
and remove; choosing one puts its settings — prompt, type, whether it may be
Nothing or takes several values, its default, and what it accepts — in the
inspector, where the settings of anything selected go.

The generator window reads **every** source the report names with one **Read
data** button, ticking **Fetch by URL** to allow http(s), and offers to go and
find any document that is not where the report says -- which is the usual state
of a report authored on another machine. Parameters are asked for beside it as a
report server's prompt pane asks: by their prompt, from a list -- shown by its
labels, and read from a dataset where the report says so -- when the report says
what they accept, starting on their default, with what is wrong with a value said
beside it. A hidden parameter, or one with no prompt, is not asked for. The
inspector does not yet offer `Hidden`, `AllowBlank` or a list read from a dataset;
a report that has them keeps them.

The **Harbor Manifest** sample is a worked example of all of it in one report:
a JSON document carried in the report, read as shipments (`$.Shipment[*]`),
flattened a level deeper into crates (`$.Shipment[*].Crates[*]`), narrowed by a
filter in the path (`[?(@.Qty >= 10)]`), an XML document read with `//Port`, and
totals aggregated over rows the report never wrote down. Its **Season**
parameter is the value of a dataset filter, so choosing another season in the
generator is a different report out of the same documents -- while the port
register, which has no season, stays as it is.

The **Harbor Dispatch** sample is the master-detail one: a shipment list whose
detail is a *second report*, `DispatchCrates.rdl`, shown once per row and handed
that row's shipment number as a parameter. Both read the same JSON document
beside them. The samples ship as `.rdl` files in the designer's Resources rather
than as code, which is what makes a pair like this possible: a `Subreport` names
a report beside it, and a report built in memory has no beside.
