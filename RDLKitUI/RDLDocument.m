#import "RDLDocument.h"
#import "RDLChange.h"
#import "RDLDesignerWindow.h"
#import "RDLEditingContext.h"
#import "RDLEditor.h"
#import "RDLKit.h"

NSString *const RDLReportDocumentType = @"rdl";

@implementation RDLDocument {
  // Re-read only when the report has moved.
  RDLStringTable *_textBesideReport;
  NSURL *_textLookedForBeside;
}

// No in-place autosave: it would overwrite a file a viewer may be reading.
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
    // RDLEditor groups every mutation itself. Don't hand this manager to AppKit's text editing: with grouping
    // by event off, typing undo throws and swallows the keystroke (see -[RDLDesignerWindow windowWillReturnUndoManager:]).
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

// NSDocument's own initialisers bypass -initWithReport:.
- (instancetype)initWithType:(NSString *)typeName error:(NSError **)error {
  (void)typeName;
  (void)error;
  return [self initWithReport:nil];
}

#pragma mark - The document architecture

- (void)makeWindowControllers {
  // Kept alive by the window controller.
  RDLEditingContext *context = [[RDLEditingContext alloc] initWithDocument:self];
  [self addWindowController:[[RDLReportDesignerWindowController alloc] initWithContext:context]];
}

// nil: the window controllers own their nibs.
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
  // Not -loadReport:, which forgets the file: subreports and data beside it must be found.
  [self installReport:r];
  return YES;
}

- (NSData *)dataOfType:(NSString *)typeName error:(NSError **)error {
  (void)typeName;
  (void)error;
  return [[self XMLString] dataUsingEncoding:NSUTF8StringEncoding];
}

// Only a report with no name takes the file's: the name is read by Globals!ReportName.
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
  [self syncParamValuesFromReport];
}

// For callers that already hold a document (the generator window, tests).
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

// Save without panels or completion handlers.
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

// Defaults are evaluated, not taken as source text.
- (void)syncParamValuesFromReport {
  _paramValues = @{};
  _multiParamValues = @{};
}

- (NSDictionary<NSString *, id> *)suppliedParameters {
  NSMutableDictionary<NSString *, id> *supplied = [NSMutableDictionary dictionaryWithDictionary:_paramValues ?: @{}];
  [supplied addEntriesFromDictionary:_multiParamValues ?: @{}];
  return supplied;
}

// A parameter's valid values may come from a query that reads earlier parameters.
- (RDLParameterValues *)parameterValues {
  return [[[RDLDataEvaluation alloc] initWithReport:_report binder:[self dataBinder]] evaluateWithParameters:[self suppliedParameters]
                                                                                                environment:[self renderEnvironment]];
}

- (void)setPreviewLanguage:(NSString *)previewLanguage {
  NSString *language = [previewLanguage length] ? [previewLanguage copy] : nil;
  if (language == _previewLanguage || [language isEqualToString:_previewLanguage])
    return;
  _previewLanguage = language;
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

// Not -setParamValue:@"": a blank is a value the parameter may refuse; this restores the report's default.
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
  RDLDataEvaluation *evaluation = [[RDLDataEvaluation alloc] initWithReport:_report binder:binder];
  [evaluation evaluateWithParameters:[self suppliedParameters] environment:[self renderEnvironment]];
  NSMutableArray *all = [[binder notes] mutableCopy] ?: [NSMutableArray array];
  [all addObjectsFromArray:evaluation.notes];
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
  // Even on failure: an empty dataset is news too.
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

// Returns the names of the datasets it supplied.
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

// Resolved beside this file as MS-RDL resolves a Subreport's ReportName; rerun before every render to pick up edits.
- (NSArray<NSString *> *)loadSubreports {
  RDLSubreportLoader *loader = [[RDLSubreportLoader alloc]
      initWithBaseURL:[self baseURL]];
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
    // Only sources some dataset reads.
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
  NSString *base = [[self.fileURL lastPathComponent] stringByDeletingPathExtension];
  if ([base length] == 0)
    base = [_report.name length] ? _report.name : @"report";
  return [base stringByAppendingPathExtension:backend.pathExtension];
}

// Laid out into a view of its own: the preview window may not be open.
// Keys spelt as strings: GNUstep has no NSPrintInfoAttributeKey.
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
  // Remote images are fetched only if reading the data was allowed to.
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
  // GNUstep's -writeToURL:options:error: doesn't always fill in the error.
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
  // Bands hold plain arrays, so items' back-pointers are refreshed here, where every load and edit passes.
  if (change.scope == RDLChangeScopeStructure || change.scope == RDLChangeScopeReport)
    [_report adoptItems];
  [[NSNotificationCenter defaultCenter]
      postNotificationName:RDLDocumentDidChangeNotification
                    object:self
                  userInfo:@{RDLChangeKey : change}];
}

@end
