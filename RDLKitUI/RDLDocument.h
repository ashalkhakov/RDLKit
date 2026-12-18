// RDLDocument — one open report, its file identity, and its undo stack.
//
// An NSDocument, and deliberately so. A report is a file; a subreport is
// another file that a report names and that a person edits beside it; and each
// of them has its own save state, its own undo stack and its own window. That
// is what Cocoa's document architecture is, so the designer uses it rather
// than keeping one report open at a time and a second answer for the rest.
//
// This is the part of the old RDLController that was genuinely about the
// document, separated from selection, canvas view state, insertion policy and
// the mutation helpers. Views observe RDLDocumentDidChangeNotification and read
// the RDLChange to decide how much to refresh; mutations go through RDLEditor,
// which is what registers undo and posts the change.
#import <AppKit/AppKit.h>
#import "RDLChange.h"
#import "RDLReportDataSource.h"

@class RDLReport;
@class RDLEditingContext;

@class RDLParameterValues;
@class RDLDataBinder;
@class RDLRenderEnvironment;
@class RDLStringTable;

@interface RDLDocument : NSDocument
// Replacing the report wholesale (open, revert) is a load, not an edit: it
// clears undo and dirty. Use RDLEditor for anything smaller.
@property (nonatomic, readonly, strong) RDLReport *report;
// The editing session this document's windows share -- selection, canvas view
// state and the editor. Weak, because a context holds the document it edits:
// what keeps it alive is the window controller looking at it, and a document
// with no windows has no selection to remember.
@property (nonatomic, weak) RDLEditingContext *context;
// Whether there are unsaved changes. NSDocument's own change count, under the
// name the designer has always used for it.
@property (nonatomic, assign, getter=isDirty) BOOL dirty;
// Parameter values used for preview and export. Not part of the report: these
// are the bindings the user is trying out, so editing them is not a document
// edit and does not dirty the file.
@property (nonatomic, readonly, copy) NSDictionary<NSString *, NSString *> *paramValues;
// The same for a parameter of several values: each value as text, in order.
// A parameter is in one of the two, never both.
@property (nonatomic, readonly, copy) NSDictionary<NSString *, NSArray<NSString *> *> *multiParamValues;
// Both, as a render is given them: text for a parameter of one value, an array
// of text for one of several -- what RDLParameterValues reads.
- (NSDictionary<NSString *, id> *)suppliedParameters;

- (instancetype)initWithReport:(RDLReport *)report;
// The same, recording its edits on `undoManager` -- a host's own, so that its
// Undo and its other editors share one history -- or on one of its own when
// nil. A host's manager is used as it is given: RDLEditor brackets every edit
// in a group of its own, which nests in whatever grouping the host does.
- (instancetype)initWithReport:(RDLReport *)report undoManager:(NSUndoManager *)undoManager;

// Rows the host has, asked for dataset by dataset each time the data is read
// (-bindDataSourcesFetchingRemote:notes:error:), with the parameters worked
// out for the values given so far. A dataset it answers nil for is read as the
// report says.
@property (nonatomic, weak) id<RDLReportDataSource> dataSource;
// The report's parameters as a render works them out: given values, defaults
// where none is given, each in its type -- what a data source is asked with.
- (NSDictionary<NSString *, id> *)workedOutParameters;

// Where this report was read from, when that is not where it will be saved: a
// sample opened out of the application's own Resources is untitled, but the
// documents it names -- its JSON, its subreports -- are beside the file it came
// from. Relative names resolve against `fileURL` when there is one and against
// this otherwise.
@property (nonatomic, copy) NSURL *originURL;
// The folder relative names are resolved against: the report's own file, else
// where it was read from, else nil.
- (NSURL *)baseURL;

- (void)loadReport:(RDLReport *)report;
- (void)loadReport:(RDLReport *)report originURL:(NSURL *)originURL;
// The report swapped for another as an *edit* rather than a load: undo and the
// file stand, and the document is dirtied by whoever notes the change. What
// re-parsing the edited source does, since a report typed out afresh is a new
// object graph rather than a change to the one that is open. Everything else
// edits the report in place through RDLEditor.
- (void)takeReport:(RDLReport *)report;
- (BOOL)openURL:(NSURL *)url error:(NSError **)error;
- (BOOL)saveToURL:(NSURL *)url error:(NSError **)error;
// Save back to `fileURL`; NO with a nil-safe error when there is no file yet.
- (BOOL)saveWithError:(NSError **)error;

- (void)syncParamValuesFromReport;
- (void)setParamValue:(NSString *)value forName:(NSString *)name;
- (void)setParamValues:(NSArray<NSString *> *)values forName:(NSString *)name;
// A value nobody has given, which is not a value given as nothing: the
// parameter goes back to what the report works out for itself. What a panel
// does for "use the report's defaults", and what its Cancel needs to put a
// value back that was not there.
- (void)clearParamValueForName:(NSString *)name;
- (void)clearGivenParameterValues;
// The report's parameters worked out from the values given so far: defaults
// where none is given, the valid values to choose from, and what is wrong.
- (RDLParameterValues *)parameterValues;
// A binder for this document: documents beside its file, and remote ones as the
// last reading of its data allowed. What previews and exports read images with.
- (RDLDataBinder *)dataBinder;

// Who the preview and an export are for: what User!Language answers, and the
// language the report's text (stringTable) is read in. nil is this machine's.
// A reader being tried out, like the parameter values: setting it is not a
// document edit and does not dirty the file.
@property (nonatomic, copy) NSString *previewLanguage;
// The report's localized text, bound to the dataset it declares as Strings
// (RDLStringTable). A host sets its own -- its bundle's table; unset, it is
// the text kept beside the report's file (+[RDLStringTable
// stringTableForReportAtURL:]), and nil when there is none.
@property (nonatomic, strong) RDLStringTable *stringTable;
// What every evaluation and render of this document is given: the reader's
// language, the report's text and where its documents are read from.
- (RDLRenderEnvironment *)renderEnvironment;


// Whether reading this document's data may fetch remote (http/https)
// documents. Set by the last read, so anything that renders again -- a
// preview, an export -- does it on the terms the reader already agreed to.
@property (nonatomic, assign) BOOL fetchesRemoteDocuments;

// Read every data source the report names -- all of them, not the first: a
// report with three datasets needs three, and one that fails should not stop
// the others. `notes` comes back with a line per source that could not be
// read; the return value is NO only when nothing could be bound at all.
//
// Documents named relatively are resolved against the report's own file. A
// document at http(s) is only fetched when asked for, because a report is a
// document that may have arrived from anywhere.
- (BOOL)bindDataSourcesFetchingRemote:(BOOL)fetchRemote
                                notes:(NSArray<NSString *> **)notes
                                error:(NSError **)error;
// Give every Subreport in this report the definition it names, found beside
// this document's file the way MS-RDL resolves a subreport, and loaded with
// its own data. Returns a line per subreport that could not be loaded.
// Called before rendering; harmless and cheap to call again.
- (NSArray<NSString *> *)loadSubreports;
// Point a data source at a file on disk, in whatever way its kind names one.
// What a viewer does when a report was authored somewhere else and its paths
// mean nothing here.
- (void)setDocumentPath:(NSString *)path forDataSourceNamed:(NSString *)name;
// The data sources whose documents could not be read, in the order the report
// lists them -- what a viewer offers to go and find.
- (NSArray<RDLDataSource *> *)unreadableDataSources;
// A document as a data source names it: beside the report, by its name, so a
// report and its data move together; anywhere else, by its full path.
- (NSString *)pathNamingDocument:(NSString *)path;
// What a render is using, one line a parameter and a data source: what the
// preview's Inputs button says, and what a check reads to see the values
// reached the render.
@property (nonatomic, readonly, copy) NSString *renderInputsSummary;

// --- Export ---------------------------------------------------------------
// The document owns the report and the parameter bindings, which is everything
// a render needs, so the decisions live here and only the save panel stays in
// the window. Generic over whatever backends the kit offers rather than
// special-casing PDF and HTML: each one supplies its own name and extension.
- (NSArray<id<RDLBackend>> *)exportBackends;
- (id<RDLBackend>)exportBackendForPathExtension:(NSString *)pathExtension;
- (NSString *)suggestedFileNameForBackend:(id<RDLBackend>)backend;
- (NSData *)exportDataUsingBackend:(id<RDLBackend>)backend;
- (BOOL)exportUsingBackend:(id<RDLBackend>)backend
                     toURL:(NSURL *)url
                     error:(NSError **)error;

// Serialized RDL for the current report — used for save, and by tests.
- (NSString *)XMLString;

// Called by RDLEditor after a mutation. Marks the document dirty and posts the
// change. Exposed so other core objects can publish; views should not call it.
- (void)noteChange:(RDLChange *)change;
// Publish without dirtying — for changes that are not document edits.
- (void)postChange:(RDLChange *)change;
@end
