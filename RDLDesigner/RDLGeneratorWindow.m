#import "RDLGeneratorWindow.h"
#import "RDLDocument.h"
#import "RDLChange.h"
#import "RDLDataView.h"
#import "RDLSamples.h"
#import "RDLCompatibility.h"
#import "RDLKit.h"
#import "RDLPane.h"

@interface RDLGeneratorWindow ()
@property (nonatomic, strong, readwrite) RDLDocument *reportDocument;
@property (nonatomic, strong) IBOutlet RDLView *preview;
@property (nonatomic, strong) IBOutlet RDLDataView *dataView;
@property (nonatomic, strong) IBOutlet NSPopUpButton *samplePopup;
@property (nonatomic, strong) IBOutlet NSButton *remoteCheck;
@property (nonatomic, strong) IBOutlet NSTextField *dataStatus;
// Copied once per backend.
@property (nonatomic, strong) IBOutlet NSButton *exportButtonPrototype;
@property (nonatomic, strong) IBOutlet NSSplitView *split;
@end

@implementation RDLGeneratorWindow

- (instancetype)initWithDocument:(RDLDocument *)document {
  self = [super initWithWindowNibName:@"RDLGeneratorWindow"];
  if (self) {
  // Set before -window loads the nib, for -windowDidLoad.
    _reportDocument = document;
    [self window];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(documentDidChange:)
                                                 name:RDLDocumentDidChangeNotification
                                               object:document];
    [self updateForDocument];
  }
  return self;
}

- (void)dealloc {
  [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)documentDidChange:(NSNotification *)note {
  RDLChange *change = [note userInfo][RDLChangeKey];
  if ([change affectsLayout])
    [self reloadPreview];
  [self updateWindowTitle];
}

#pragma mark - UI

- (void)windowDidLoad {
  [super windowDidLoad];
  _dataView.document = _reportDocument;

  for (NSDictionary *sample in [RDLSamples catalog])
    [_samplePopup addItemWithTitle:sample[@"title"]];

  NSView *content = [[self window] contentView];
  NSRect place = [_exportButtonPrototype frame];
  const CGFloat step = NSWidth(place) + 10;
  CGFloat x = NSMinX(place);
  for (id<RDLBackend> backend in [_reportDocument exportBackends]) {
    NSButton *button = RDLCopyOfPrototype(_exportButtonPrototype);
    [button setFrameOrigin:NSMakePoint(x, NSMinY(place))];
    [button setTitle:[backend.pathExtension uppercaseString]];
    [content addSubview:button];
    x -= step;
  }
  // Sized here because the XIB cannot know how many export buttons there are.
  NSRect status = [_dataStatus frame];
  status.size.width = MAX(80, x + step - 10 - NSMinX(status));
  [_dataStatus setFrame:status];
}

- (void)reloadPreview {
  _preview.report = _reportDocument.report;
  _preview.paramValues = [_reportDocument suppliedParameters];
  _preview.documentBinder = [_reportDocument dataBinder];
  [_preview reloadLayout];
}

- (void)updateWindowTitle {
  [[self window] setTitle:[NSString stringWithFormat:@"RDLDesigner Generator — %@",
                                                     _reportDocument.report.name ?: @"Report"]];
}

- (void)updateForDocument {
  [_dataView reload];
  [self reloadPreview];
  [self updateWindowTitle];
}

#pragma mark - Loading

- (void)samplePicked:(NSPopUpButton *)sender {
  NSInteger i = [sender indexOfSelectedItem] - 1;
  NSArray *catalog = [RDLSamples catalog];
  if (i >= 0 && i < (NSInteger)[catalog count]) {
    NSString *sampleId = catalog[(NSUInteger)i][@"id"];
    [_reportDocument loadReport:[RDLSamples reportWithId:sampleId]
                      originURL:[RDLSamples URLForSampleWithId:sampleId]];
    [self updateForDocument];
  }
  [sender selectItemAtIndex:0];
}

- (void)openRdl:(id)sender {
  RDL_UNUSED(sender);
  [self openDocument:sender];
}

// A menu action too: this window is in the responder chain.
- (void)openDocument:(id)sender {
  RDL_UNUSED(sender);
  NSOpenPanel *p = [NSOpenPanel openPanel];
  [p setAllowedFileTypes:@[ @"rdl", @"rdlc", @"xml" ]];
  [p setCanChooseFiles:YES];
  [p setCanChooseDirectories:NO];
  if ([p runModal] != NSOKButton)
    return;
  NSError *err = nil;
  if (![_reportDocument openURL:[p URL] error:&err]) {
    [self presentError:err title:@"Could not open RDL"];
    return;
  }
  [self updateForDocument];
}

- (NSString *)readDataFetchingRemote:(BOOL)fetchRemote {
  NSArray<NSString *> *notes = nil;
  NSError *err = nil;
  [_reportDocument bindDataSourcesFetchingRemote:fetchRemote notes:&notes error:&err];
  NSUInteger rows = 0, bound = 0;
  for (RDLDataSet *ds in _reportDocument.report.dataSets) {
    if ([ds.rows count]) {
      bound += 1;
      rows += [ds.rows count];
    }
  }
  NSString *summary =
      [NSString stringWithFormat:@"%lu dataset%@ read, %lu row%@", (unsigned long)bound,
                                 bound == 1 ? @"" : @"s", (unsigned long)rows,
                                 rows == 1 ? @"" : @"s"];
  if ([notes count])
    summary = [summary stringByAppendingFormat:@" — %@",
                                               [notes componentsJoinedByString:@"; "]];
  [_dataStatus setStringValue:summary];
  [self updateForDocument];
  return summary;
}

- (void)bindData:(id)sender {
  RDL_UNUSED(sender);
  [self readDataFetchingRemote:[_remoteCheck state] == NSOnState];
  // Paths from a report authored elsewhere rarely resolve here; offer to find each.
  for (RDLDataSource *source in [_reportDocument unreadableDataSources]) {
    NSOpenPanel *p = [NSOpenPanel openPanel];
    [p setCanChooseFiles:YES];
    [p setCanChooseDirectories:NO];
    [p setTitle:[NSString stringWithFormat:@"Find the document for '%@'", source.name ?: @""]];
    [p setMessage:[NSString stringWithFormat:@"'%@' reads %@, which is not where the report "
                                             @"says it is.",
                                             source.name ?: @"",
                                             source.connectString ?: @""]];
    if ([p runModal] != NSOKButton)
      continue;
    [_reportDocument setDocumentPath:[[p URL] path] forDataSourceNamed:source.name];
    [self readDataFetchingRemote:[_remoteCheck state] == NSOnState];
  }
}

#pragma mark - Export

- (void)exportFrontmost:(NSButton *)sender {
  [self exportUsingBackend:
            [_reportDocument exportBackendForPathExtension:[[sender title] lowercaseString]]];
}

- (void)exportPDF:(id)sender {
  RDL_UNUSED(sender);
  [self exportUsingBackend:[_reportDocument exportBackendForPathExtension:@"pdf"]];
}

- (void)exportHTML:(id)sender {
  RDL_UNUSED(sender);
  [self exportUsingBackend:[_reportDocument exportBackendForPathExtension:@"html"]];
}

- (void)exportUsingBackend:(id<RDLBackend>)backend {
  if (backend == nil)
    return;
  NSMutableArray *types = [NSMutableArray array];
  for (id<RDLBackend> b in [_reportDocument exportBackends])
    [types addObject:b.pathExtension];
  NSSavePanel *p = [NSSavePanel savePanel];
  [p setAllowedFileTypes:types];
  [p setNameFieldStringValue:[_reportDocument suggestedFileNameForBackend:backend]];
  if ([p runModal] != NSOKButton)
    return;
  NSURL *url = [p URL];
  id<RDLBackend> chosen =
      [_reportDocument exportBackendForPathExtension:[url pathExtension]] ?: backend;
  NSError *err = nil;
  if (![_reportDocument exportUsingBackend:chosen toURL:url error:&err])
    [self presentError:err title:@"Could not export"];
}

- (void)presentError:(NSError *)error title:(NSString *)title {
  NSAlert *a = [[NSAlert alloc] init];
  [a setMessageText:title];
  [a setInformativeText:error.localizedDescription ?: @""];
  [a runModal];
}

@end
