/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLSubreportLoader.h"
#import "RDLDataProvider.h"
#import "RDLParser.h"
#import "RDLLayoutEngine.h"
#import "RDLStringTable.h"

static NSError *RDLSubreportError(NSInteger code, NSString *message) {
  return [NSError errorWithDomain:@"RDLKit"
                             code:code
                         userInfo:@{NSLocalizedDescriptionKey : message ?: @"subreport error"}];
}

@implementation RDLSubreportLoader {
  // Per resolved path, so a subreport in a detail row is read once; NSNull marks an unreadable one.
  NSMutableDictionary<NSString *, id> *_cache;
  NSMutableArray<NSString *> *_notes;
}

- (instancetype)initWithBaseURL:(NSURL *)baseURL {
  self = [super init];
  if (self == nil)
    return nil;
  _baseURL = [baseURL copy];
  _cache = [NSMutableDictionary dictionary];
  _notes = [NSMutableArray array];
  _maximumDepth = 5;
  return self;
}

- (instancetype)init {
  return [self initWithBaseURL:nil];
}

- (NSArray<NSString *> *)notes {
  return [_notes copy];
}

- (RDLDataBinder *)binder {
  if (_binder == nil)
    _binder = [[RDLDataBinder alloc] initWithBaseURL:_baseURL];
  return _binder;
}

#pragma mark - Where a name points

- (NSURL *)URLForReportName:(NSString *)reportName {
  NSString *name =
      [reportName stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  if ([name length] == 0)
    return nil;
  // A local viewer: a leading slash means the base folder, not the file system's root.
  while ([name hasPrefix:@"/"])
    name = [name substringFromIndex:1];
  if ([name length] == 0)
    return nil;
  NSFileManager *fm = [NSFileManager defaultManager];
  NSURL *base = _baseURL ?: [NSURL fileURLWithPath:[fm currentDirectoryPath] isDirectory:YES];
  // A name may carry folders ("detail/Crates"); a URL component would escape the slash.
  NSString *full = [[base path] stringByAppendingPathComponent:name];
  NSURL *url = [[NSURL fileURLWithPath:full] URLByStandardizingPath];
  // "Crates" is Crates.rdl beside it.
  if ([[name pathExtension] length] == 0) {
    NSURL *withExtension = [url URLByAppendingPathExtension:@"rdl"];
    if (![fm fileExistsAtPath:[withExtension path]] && [fm fileExistsAtPath:[url path]])
      return url;
    return withExtension;
  }
  return url;
}

#pragma mark - Loading one

- (RDLReport *)reportNamed:(NSString *)reportName error:(NSError **)error {
  NSURL *url = [self URLForReportName:reportName];
  if (url == nil) {
    if (error)
      *error = RDLSubreportError(40, @"the subreport names no report");
    return nil;
  }
  NSString *key = [url path] ?: [url absoluteString];
  id cached = _cache[key];
  if (cached == [NSNull null]) {
    if (error)
      *error = RDLSubreportError(41, [NSString stringWithFormat:@"subreport '%@' could not be read",
                                                                reportName]);
    return nil;
  }
  if (cached != nil)
    return cached;

  NSError *readError = nil;
  NSString *xml = [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding
                                              error:&readError];
  RDLReport *report = nil;
  if (xml == nil) {
    readError = RDLSubreportError(
        41, [NSString stringWithFormat:@"subreport '%@' could not be read from %@: %@", reportName,
                                       [url path] ?: url,
                                       readError.localizedDescription ?: @"no such file"]);
  } else {
    report = [RDLParser reportFromXMLString:xml error:&readError];
    if (report == nil)
      readError = RDLSubreportError(
          42, [NSString stringWithFormat:@"subreport '%@' could not be parsed: %@", reportName,
                                         readError.localizedDescription ?: @"unreadable"]);
  }
  if (report == nil) {
    _cache[key] = [NSNull null];
    [_notes addObject:readError.localizedDescription];
    if (error)
      *error = readError;
    return nil;
  }
  // MS-RDL 2010 has no element for a report's name: it is the file's.
  report.name = [[url lastPathComponent] stringByDeletingPathExtension];
  _cache[key] = report;
  // Its own folder for data, but the parent binder's policy on remote fetches.
  RDLDataBinder *own = [[RDLDataBinder alloc] initWithBaseURL:[url URLByDeletingLastPathComponent]];
  own.providers = self.binder.providers;
  own.allowsRemoteDocuments = self.binder.allowsRemoteDocuments;
  [own bindReport:report error:NULL];
  for (NSString *note in own.notes) {
    NSString *line = [NSString stringWithFormat:@"%@: %@", report.name, note];
    if (![_notes containsObject:line])
      [_notes addObject:line];
  }
  RDLStringTable *text = [RDLStringTable stringTableForReportAtURL:url] ?: _environment.stringTable;
  NSError *textError = nil;
  if (text != nil && ![text bindToReport:report language:_environment.userLanguage error:&textError])
    [_notes addObject:[NSString stringWithFormat:@"%@: %@: %@", report.name, RDLStringTableDataSetName,
                                                 textError.localizedDescription ?: @"could not bind"]];
  return report;
}

#pragma mark - Loading a whole report's worth

- (BOOL)loadInto:(RDLReport *)report depth:(NSUInteger)depth seen:(NSMutableSet *)seen
           found:(NSUInteger *)found loaded:(NSUInteger *)loaded {
  NSValue *identity = [NSValue valueWithNonretainedObject:report];
  if ([seen containsObject:identity])
    return YES;
  [seen addObject:identity];
  BOOL ok = YES;
  for (RDLItem *item in [report allItemsIncludingNested]) {
    if (![item isKindOfClass:[RDLSubreport class]])
      continue;
    RDLSubreport *sub = (RDLSubreport *)item;
    *found += 1;
    if ([sub.reportName length] == 0) {
      [_notes addObject:[NSString stringWithFormat:@"subreport '%@' names no report",
                                                   sub.name ?: @"(unnamed)"]];
      ok = NO;
      continue;
    }
    if (depth >= _maximumDepth) {
      [_notes addObject:[NSString stringWithFormat:
                                      @"subreport '%@' is more than %lu deep and was not loaded",
                                      sub.reportName, (unsigned long)_maximumDepth]];
      ok = NO;
      continue;
    }
    NSError *one = nil;
    RDLReport *definition = [self reportNamed:sub.reportName error:&one];
    if (definition == nil) {
      ok = NO;
      continue;
    }
    sub.definition = definition;
    *loaded += 1;
    if (![self loadInto:definition depth:depth + 1 seen:seen found:found loaded:loaded])
      ok = NO;
  }
  return ok;
}

- (BOOL)loadSubreportsInReport:(RDLReport *)report error:(NSError **)error {
  if (report == nil)
    return YES;
  NSUInteger found = 0, loaded = 0;
  NSMutableSet *seen = [NSMutableSet set];
  BOOL ok = [self loadInto:report depth:0 seen:seen found:&found loaded:&loaded];
  if (ok || loaded > 0)
    return YES;
  if (found > 0 && error)
    *error = RDLSubreportError(
        43, [NSString stringWithFormat:@"no subreport could be loaded: %@",
                                       [_notes firstObject] ?: @"nothing was found"]);
  return found == 0;
}

@end
