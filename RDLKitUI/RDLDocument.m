#import "RDLDocument.h"
#import "RDLChange.h"
#import "RDLDesignerWindow.h"
#import "RDLEditingContext.h"
#import "RDLEditor.h"
#import "RDLKit.h"

// The document type in the two places that name one: the save panel's
// extension, and what NSDocument passes back as `typeName`. One report format,
// so nothing here switches on it -- it is written down once instead of being
// spelled out at each call site.
NSString *const RDLReportDocumentType = @"rdl";

@implementation RDLDocument {
  // The text found beside the report, and the file it was looked for beside --
  // so it is read again only when the report has moved.
  RDLStringTable *_textBesideReport;
  NSURL *_textLookedForBeside;
}

// A report is saved when the person says so. In-place autosaving would write
// over the file a viewer may be reading, and the designer has no versions
// browser to recover from.
+ (BOOL)autosavesInPlace {
  return NO;
}

- (instancetype)initWithReport:(RDLReport *)report {
  return [self initWithReport:report undoManager:nil];
}

- (instancetype)initWithReport:(RDLReport *)report undoManager:(NSUndoManager *)hostUndo {
  self = [super init];
  if (self) {
    _report = report ?: [RDLReport emptyReportNamed:@"Untitled"];
    NSUndoManager *undo = hostUndo ?: [[NSUndoManager alloc] init];
    // RDLEditor brackets every mutation in an explicit group, so the automatic
    // per-event grouping would only add an outer layer that collapses
    // unrelated edits and makes granularity depend on run-loop timing.
    //
    // IMPORTANT: because of this, do NOT hand this undo manager to AppKit for
    // text editing. AppKit registers typing undo without opening a group of
    // its own, which with grouping-by-event off throws "must begin a group
    // before registering undo" -- and the exception is swallowed along with
    // the keystroke, so text fields quietly stop accepting input. Give field
    // editors their own manager instead (see RDLExpressionFieldEditor), and
    // see -[RDLDesignerWindow windowWillReturnUndoManager:], which is where a
    // document window would otherwise hand this one to the field editor.
    if (hostUndo == nil)
      [undo setGroupsByEvent:NO];
    [self setUndoManager:undo];
    [self setFileType:RDLReportDocumentType];

    _paramValues = @{};
    _multiParamValues = @{};
    [self syncParamValuesFromReport];
  }
  return self;
}

- (instancetype)init {
  return [self initWithReport:nil];
}

// Opened through the document controller: NSDocument makes the instance with
// -initWithType: or -initWithContentsOfURL:, neither of which goes through
// -initWithReport:.
- (instancetype)initWithType:(NSString *)typeName error:(NSError **)error {
  (void)typeName;
  (void)error;
  return [self initWithReport:nil];
}

#pragma mark - The document architecture

- (void)makeWindowControllers {
  // The session belongs to the window: it holds the selection and the canvas
  // state, and it is the window controller that keeps it alive.
  RDLEditingContext *context = [[RDLEditingContext alloc] initWithDocument:self];
  [self addWindowController:[[RDLReportDesignerWindowController alloc] initWithContext:context]];
}

// nil: the window controllers own their nibs, which is what lets a document
// have more than one kind of window on it.
- (NSString *)windowNibName {
  return nil;
}

- (BOOL)isDirty {
  return [self isDocumentEdited];
}

- (void)setDirty:(BOOL)dirty {
  [self updateChangeCount:dirty ? NSChangeDone : NSChangeCleared];
}

- (BOOL)readFromData:(NSData *)data ofType:(NSString *)typeName error:(NSError **)error {
  (void)typeName;
  NSString *xml = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
  RDLReport *r = xml ? [RDLParser reportFromXMLString:xml error:error] : nil;
  if (r == nil)
    return NO;
  // NSDocument names the file before it reads it -- File > Open, Edit
  // Subreport, a second window on the same file, Revert -- and the document
  // is that file. This used to go through -loadReport:, which is for a report
  // that comes from nowhere and so forgets the file: an opened report was
  // "Untitled", Save asked where, and nothing beside it (its data, its
  // subreports) could be found.
  [self installReport:r];
  return YES;
}

- (NSData *)dataOfType:(NSString *)typeName error:(NSError **)error {
  (void)typeName;
  (void)error;
  return [[self XMLString] dataUsingEncoding:NSUTF8StringEncoding];
}

// A report that has no name of its own takes the file's, so a new report is
// not called nothing. One that has a name keeps it: the name is the report's,
// written in the file and read by `Globals!ReportName`, and saving -- which
// also happens for autosave and for a temporary write -- used to overwrite a
// name typed in the inspector with the file's basename.
- (void)setFileURL:(NSURL *)url {
  [super setFileURL:url];
  NSString *base = [[url lastPathComponent] stringByDeletingPathExtension];
  if ([base length] && [_report.name length] == 0) {
    _report.name = base;
    [self postChange:[RDLChange reportChange:@[ @"name" ]]];
  }
}

#pragma mark - Loading and saving

- (NSURL *)baseURL {
  NSURL *file = self.fileURL ?: _originURL;
  return file ? [file URLByDeletingLastPathComponent] : nil;
}

- (void)loadReport:(RDLReport *)report {
  [self loadReport:report originURL:nil];
}

- (void)loadReport:(RDLReport *)report originURL:(NSURL *)originURL {
  if (report == nil)
    return;
  [super setFileURL:nil];
  self.originURL = originURL;
  [self installReport:report];
}

// The report this document now holds, as read: no undo before it, nothing
// changed, and its parameters' values its own. Which file it is, is the
// caller's to say.
- (void)installReport:(RDLReport *)report {
  _report = report;
  [[self undoManager] removeAllActions];
  self.dirty = NO;
  [self syncParamValuesFromReport];
  [self postChange:[RDLChange changeWithScope:RDLChangeScopeReport]];
}

- (void)takeReport:(RDLReport *)report {
  if (report == nil || report == _report)
    return;
  _report = report;
  // The parameters a preview is run with belong to the report, so a report
  // typed out afresh brings its own; the file, undo and dirty are untouched
  // because this is an edit of the open document, not another document.
  [self syncParamValuesFromReport];
}

// Reading into a document that already exists, rather than making one. The
// document controller's own path goes through -readFromData:; this is for the
// places that have a document in hand -- the generator window, and the tests.
- (BOOL)openURL:(NSURL *)url error:(NSError **)error {
  if (![self readFromURL:url ofType:RDLReportDocumentType error:error])
    return NO;
  self.fileURL = url;
  self.dirty = NO;
  return YES;
}

- (NSString *)XMLString {
  return [RDLWriter XMLStringFromReport:_report];
}

// Writing to a named file, without the panels and the completion handlers:
// what File > Save does once it knows where, and what a test does. -setFileURL:
// renames the report to match.
- (BOOL)saveToURL:(NSURL *)url error:(NSError **)error {
  if (url == nil)
    return NO;
  if (![self writeToURL:url ofType:RDLReportDocumentType error:error])
    return NO;
  self.fileURL = url;
  self.dirty = NO;
  return YES;
}

- (BOOL)saveWithError:(NSError **)error {
  if (self.fileURL == nil) {
    if (error)
      *error = [NSError errorWithDomain:@"RDLDocument"
                                   code:1
                               userInfo:@{NSLocalizedDescriptionKey :
                                            @"This report has no file yet."}];
    return NO;
  }
  return [self saveToURL:self.fileURL error:error];
}

#pragma mark - Parameters and data

// A newly loaded report has been given no values: its parameters have their
// defaults, which the report works out -- an expression's by evaluating it,
// not as the text of its source.
- (void)syncParamValuesFromReport {
  _paramValues = @{};
  _multiParamValues = @{};
}

- (NSDictionary<NSString *, id> *)suppliedParameters {
  NSMutableDictionary<NSString *, id> *supplied = [NSMutableDictionary dictionaryWithDictionary:_paramValues ?: @{}];
  [supplied addEntriesFromDictionary:_multiParamValues ?: @{}];
  return supplied;
}

// Evaluating the data sources as it goes: a parameter's list may come from a
// query that reads the parameters before it.
- (RDLParameterValues *)parameterValues {
  return [[[RDLDataEvaluation alloc] initWithReport:_report binder:[self dataBinder]] evaluateWithParameters:[self suppliedParameters]
                                                                                                environment:[self renderEnvironment]];
}

- (void)setPreviewLanguage:(NSString *)previewLanguage {
  NSString *language = [previewLanguage length] ? [previewLanguage copy] : nil;
  if (language == _previewLanguage || [language isEqualToString:_previewLanguage])
    return;
  _previewLanguage = language;
  // The report's text in the new language, and a parameter whose default
  // reads it worked out again.
  [self parameterValuesDidChange];
}

- (RDLStringTable *)stringTable {
  if (_stringTable != nil)
    return _stringTable;
  NSURL *file = self.fileURL ?: _originURL;
  if (file == nil)
    return nil;
  if (![file isEqual:_textLookedForBeside]) {
    _textLookedForBeside = file;
    _textBesideReport = [RDLStringTable stringTableForReportAtURL:file];
  }
  return _textBesideReport;
}

- (RDLRenderEnvironment *)renderEnvironment {
  RDLRenderEnvironment *environment = [[RDLRenderEnvironment alloc] init];
  environment.userLanguage = self.previewLanguage;
  environment.stringTable = [self stringTable];
  environment.documentBinder = [self dataBinder];
  return environment;
}

- (RDLDataBinder *)dataBinder {
  RDLDataBinder *binder = [[RDLDataBinder alloc] initWithBaseURL:[self baseURL]];
  binder.allowsRemoteDocuments = self.fetchesRemoteDocuments;
  return binder;
}

// A parameter's value is in one of the two dictionaries, so giving it in one
// takes it out of the other.
static NSDictionary *RDLWithoutKey(NSDictionary *values, NSString *key) {
  if (values[key] == nil)
    return values;
  NSMutableDictionary *without = [values mutableCopy];
  [without removeObjectForKey:key];
  return without;
}

- (void)setParamValue:(NSString *)value forName:(NSString *)name {
  if ([name length] == 0)
    return;
  NSMutableDictionary *pv = [_paramValues mutableCopy] ?: [NSMutableDictionary dictionary];
  pv[name] = value ?: @"";
  _paramValues = pv;
  _multiParamValues = RDLWithoutKey(_multiParamValues, name);
  [self parameterValuesDidChange];
}

- (void)setParamValues:(NSArray<NSString *> *)values forName:(NSString *)name {
  if ([name length] == 0)
    return;
  NSMutableDictionary *pv = [_multiParamValues mutableCopy] ?: [NSMutableDictionary dictionary];
  pv[name] = [values copy] ?: @[];
  _multiParamValues = pv;
  _paramValues = RDLWithoutKey(_paramValues, name);
  [self parameterValuesDidChange];
}

// A value nobody has given, which is not the same as a value given as
// nothing: the parameter goes back to whatever the report works out for
// itself, and a blank -- which a parameter may refuse -- is a value like any
// other. That is why this cannot be spelled -setParamValue:@"".
- (void)clearParamValueForName:(NSString *)name {
  if ([name length] == 0)
    return;
  _paramValues = RDLWithoutKey(_paramValues, name);
  _multiParamValues = RDLWithoutKey(_multiParamValues, name);
  [self parameterValuesDidChange];
}

- (void)clearGivenParameterValues {
  if ([_paramValues count] == 0 && [_multiParamValues count] == 0)
    return;
  _paramValues = @{};
  _multiParamValues = @{};
  [self parameterValuesDidChange];
}

- (void)parameterValuesDidChange {
  // A query that reads the parameter reads the new value before anything is
  // shown with it.
  [self parameterValues];
  // A preview binding, not a document edit: publish but do not dirty.
  [self postChange:[RDLChange dataChange]];
}


- (BOOL)bindDataSourcesFetchingRemote:(BOOL)fetchRemote
                                notes:(NSArray<NSString *> **)notes
                                error:(NSError **)error {
  RDLDataBinder *binder = [[RDLDataBinder alloc]
      initWithBaseURL:[self baseURL]];
  binder.allowsRemoteDocuments = fetchRemote;
  self.fetchesRemoteDocuments = fetchRemote;
  BOOL ok = [binder bindReport:_report error:error];
  // The sources that read the parameters, for the values given so far.
  RDLDataEvaluation *evaluation = [[RDLDataEvaluation alloc] initWithReport:_report binder:binder];
  [evaluation evaluateWithParameters:[self suppliedParameters] environment:[self renderEnvironment]];
  // A subreport is data too, in the sense that matters here: nothing shows
  // until its definition has been found and its own sources read.
  NSMutableArray *all = [[binder notes] mutableCopy] ?: [NSMutableArray array];
  [all addObjectsFromArray:evaluation.notes];
  // What the host has, over what the report's own sources gave -- and nothing
  // said about a source the host stood in for.
  NSSet<NSString *> *supplied = [self bindRowsFromDataSource];
  for (NSString *name in supplied) {
    NSString *prefix = [name stringByAppendingString:@":"];
    for (NSString *note in [all copy])
      if ([note hasPrefix:prefix])
        [all removeObject:note];
  }
  [all addObjectsFromArray:[self loadSubreports]];
  if (notes)
    *notes = all;
  // Rows are what a render reads, so this is a data change whether it went
  // well or badly -- a dataset that came back empty is news too.
  [self noteChange:[RDLChange dataChange]];
  return ok;
}

- (NSDictionary<NSString *, id> *)workedOutParameters {
  NSMutableDictionary<NSString *, id> *values = [NSMutableDictionary dictionary];
  for (RDLParameterValue *value in [[self parameterValues] values])
    if (value.parameter.name && value.value)
      values[value.parameter.name] = value.value;
  return values;
}

// Each dataset the data source has rows for, bound to them. Returns the names
// of the datasets it supplied.
- (NSSet<NSString *> *)bindRowsFromDataSource {
  id<RDLReportDataSource> source = self.dataSource;
  NSMutableSet<NSString *> *supplied = [NSMutableSet set];
  if (source == nil)
    return supplied;
  NSDictionary<NSString *, id> *parameters = [self workedOutParameters];
  for (RDLDataSet *dataSet in [_report.dataSets copy]) {
    if ([dataSet.name length] == 0)
      continue;
    id rows = [source rowsForDataSet:dataSet.name inReport:_report parameters:parameters];
    NSError *error = nil;
    BOOL bound = NO;
    if ([rows isKindOfClass:[NSString class]])
      bound = [RDLGenerator bindJSONString:rows toDataSet:dataSet.name inReport:_report error:&error];
    else if ([rows isKindOfClass:[NSArray class]])
      bound = [RDLGenerator bindRows:rows toDataSet:dataSet.name inReport:_report error:&error];
    else if (rows != nil)
      NSLog(@"RDLDocument: the data source answered %@ for %@, not rows", [rows class], dataSet.name);
    if (bound)
      [supplied addObject:dataSet.name];
    else if (error)
      NSLog(@"RDLDocument: rows for %@ could not be bound: %@", dataSet.name,
            error.localizedDescription);
  }
  return supplied;
}

// The reports this one shows inside itself. Resolved beside this document's
// file, the way MS-RDL resolves a Subreport's ReportName, and loaded with
// their own data -- a subreport with no definition renders as the spec's
// "Error: Subreport could not be shown", so this is what stands between a
// correct report and that message.
//
// Best effort and repeatable: called before anything renders, so a subreport
// edited and saved in its own window is picked up the next time this one is
// previewed.
- (NSArray<NSString *> *)loadSubreports {
  RDLSubreportLoader *loader = [[RDLSubreportLoader alloc]
      initWithBaseURL:[self baseURL]];
  // Each with its text for the reader the preview is for.
  loader.environment = [self renderEnvironment];
  [loader loadSubreportsInReport:_report error:NULL];
  return loader.notes;
}

- (void)setDocumentPath:(NSString *)path forDataSourceNamed:(NSString *)name {
  RDLDataSource *source = [_report dataSourceNamed:name];
  if (source == nil || [path length] == 0)
    return;
  NSString *moved = [source connectStringMovedToDocument:path];
  if (moved == nil)
    return;
  source.connectString = moved;
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeReport]];
}

- (NSString *)pathNamingDocument:(NSString *)path {
  NSString *beside = [[self.fileURL path] stringByDeletingLastPathComponent];
  if ([beside length] && [path hasPrefix:[beside stringByAppendingString:@"/"]])
    return [path substringFromIndex:[beside length] + 1];
  return path;
}

- (NSString *)renderInputsSummary {
  NSMutableArray<NSString *> *said = [NSMutableArray array];
  for (RDLParameter *p in _report.parameters) {
    if (p.hidden || p.prompt == nil)
      continue;
    NSString *value = self.paramValues[p.name];
    if (value == nil) {
      NSArray<NSString *> *several = self.multiParamValues[p.name];
      value = [several count] ? [several componentsJoinedByString:@", "] : nil;
    }
    if (value == nil) {
      RDLParameterValue *worked = [[self parameterValues] valueNamed:p.name];
      value = worked.value ? [RDLExpression formatValue:worked.value format:nil language:nil] : nil;
    }
    [said addObject:[NSString stringWithFormat:@"%@: %@", [p.prompt length] ? p.prompt : p.name,
                                               [value length] ? value : @"—"]];
  }
  for (RDLDataSource *source in _report.dataSources)
    [said addObject:[NSString stringWithFormat:@"%@ reads %@", source.name ?: @"",
                                               source.connectString ?: @"nothing"]];
  return [said componentsJoinedByString:@"\n"];
}

- (NSArray<RDLDataSource *> *)unreadableDataSources {
  RDLDataBinder *binder = [[RDLDataBinder alloc]
      initWithBaseURL:[self baseURL]];
  NSMutableArray *out = [NSMutableArray array];
  [_report resolveDataSources];
  for (RDLDataSource *source in _report.dataSources) {
    // Only the ones something actually reads: a source no dataset names is
    // not a problem to put in front of anyone.
    BOOL used = NO;
    for (RDLDataSet *ds in _report.dataSets)
      if (ds.dataSource == source)
        used = YES;
    if (!used || [source.connectString length] == 0)
      continue;
    RDLDataSet *probe = nil;
    for (RDLDataSet *ds in _report.dataSets)
      if (ds.dataSource == source && probe == nil)
        probe = ds;
    NSError *why = nil;
    NSArray *saved = probe.rows;
    if (![binder bindDataSet:probe inReport:_report error:&why])
      [out addObject:source];
    probe.rows = saved ?: probe.rows;
  }
  return out;
}

#pragma mark - Export

- (NSArray<id<RDLBackend>> *)exportBackends {
  return [RDLGenerator backends];
}

- (id<RDLBackend>)exportBackendForPathExtension:(NSString *)pathExtension {
  for (id<RDLBackend> b in [self exportBackends]) {
    if ([b.pathExtension caseInsensitiveCompare:pathExtension] == NSOrderedSame)
      return b;
  }
  return nil;
}

- (NSString *)suggestedFileNameForBackend:(id<RDLBackend>)backend {
  // The file on disk, when there is one, is a better basis than the report
  // name: it is what the user last chose to call this.
  NSString *base = [[self.fileURL lastPathComponent] stringByDeletingPathExtension];
  if ([base length] == 0)
    base = [_report.name length] ? _report.name : @"report";
  return [base stringByAppendingPathExtension:backend.pathExtension];
}

// Printing is NSDocument's, which is how the File menu, Cmd-P and the print
// panel all reach it. The report is laid out into a view of its own for the
// occasion -- the preview's view belongs to the preview window, which may not
// be open -- with its subreports found first, as any render needs.
// The keys are NSPrintInfo's own; spelt as strings because GNUstep has no
// NSPrintInfoAttributeKey and on macOS that name is a typedef of NSString.
- (NSPrintOperation *)printOperationWithSettings:(NSDictionary<NSString *, id> *)settings
                                           error:(NSError **)error {
  RDL_UNUSED(error);
  [self loadSubreports];
  RDLView *view = [[RDLView alloc] initWithFrame:NSZeroRect];
  view.report = _report;
  view.paramValues = [self suppliedParameters];
  view.documentBinder = [self dataBinder];
  view.userLanguage = self.previewLanguage;
  [view reloadLayout];
  NSPrintInfo *from = [self printInfo] ?: [NSPrintInfo sharedPrintInfo];
  NSPrintInfo *info = [[NSPrintInfo alloc] initWithDictionary:[from dictionary] ?: @{}];
  if ([settings count])
    [[info dictionary] addEntriesFromDictionary:settings];
  return [view printOperationWithPrintInfo:info];
}

- (NSData *)exportDataUsingBackend:(id<RDLBackend>)backend {
  if (backend == nil)
    return nil;
  [self loadSubreports];
  // External images are read as the data is: beside the report, and remote
  // ones only if reading the data was allowed to fetch them.
  RDLRenderEnvironment *environment = [self renderEnvironment];
  return [RDLGenerator renderReport:_report
                         parameters:[self suppliedParameters]
                       usingBackend:backend
                        environment:environment];
}

- (BOOL)exportUsingBackend:(id<RDLBackend>)backend
                     toURL:(NSURL *)url
                     error:(NSError **)error {
  // What a report server would refuse to render, this refuses to export.
  NSArray<RDLParameterValue *> *refused = [[self parameterValues] problems];
  if ([refused count]) {
    if (error) {
      NSMutableArray<NSString *> *reasons = [NSMutableArray array];
      for (RDLParameterValue *value in refused)
        [reasons addObject:value.problemDescription ?: @""];
      *error = [NSError errorWithDomain:@"RDLDocument" code:4 userInfo:@{
        NSLocalizedDescriptionKey : [reasons componentsJoinedByString:@"\n"]
      }];
    }
    return NO;
  }
  NSData *data = [self exportDataUsingBackend:backend];
  if (data == nil || url == nil) {
    if (error)
      *error = [NSError errorWithDomain:@"RDLDocument" code:2 userInfo:@{
        NSLocalizedDescriptionKey : @"Nothing to export"
      }];
    return NO;
  }
  NSError *writeError = nil;
  if ([data writeToURL:url options:NSDataWritingAtomic error:&writeError])
    return YES;
  // A failure has to carry a reason. -writeToURL:options:error: fills one in on
  // macOS and does not always on GNUstep, and "it failed, no idea why" is not
  // something to hand a person looking at a save dialog.
  if (error)
    *error = writeError
                 ?: [NSError errorWithDomain:@"RDLDocument"
                                        code:3
                                    userInfo:@{
                                      NSLocalizedDescriptionKey : [NSString
                                          stringWithFormat:@"Could not write %@", [url path]]
                                    }];
  return NO;
}

#pragma mark - Change publication

- (void)noteChange:(RDLChange *)change {
  self.dirty = YES;
  [self postChange:change];
}

- (void)postChange:(RDLChange *)change {
  if (change == nil)
    return;
  // The bands hold plain arrays, so nothing tells an item it has joined a
  // report. This is the one place every load and every edit passes through, so
  // the back-pointers are refreshed here rather than at each mutation.
  if (change.scope == RDLChangeScopeStructure || change.scope == RDLChangeScopeReport)
    [_report adoptItems];
  [[NSNotificationCenter defaultCenter]
      postNotificationName:RDLDocumentDidChangeNotification
                    object:self
                  userInfo:@{RDLChangeKey : change}];
}

@end
