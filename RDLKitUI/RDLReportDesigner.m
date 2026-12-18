#import "RDLReportDesigner.h"
#import "RDLReportDesignerInternal.h"
#import "RDLKitUIBundle.h"
#import "RDLChange.h"
#import "RDLSelection.h"
#import "RDLPreviewWindow.h"
#import "RDLGroupsView.h"
#import "RDLSourceView.h"
#import "RDLCanvasView.h"
#import "RDLEditingContext.h"
#import "RDLInspectorView.h"
#import "RDLDataView.h"
#import "RDLExpressionHelper.h"
#import "RDLOutlineDataSource.h"
#import "RDLKit.h"
#import "RDLDocument.h"
#import "RDLSamples.h"
#import "RDLCompatibility.h"
#import "RDLTabBadge.h"
#import "RDLDatasetNavigator.h"
#import "RDLDataSourceNavigator.h"
#import "RDLParameterInspectorView.h"
#import "RDLProblemsView.h"
#import "RDLParameterNavigator.h"
#import "RDLDataSourceView.h"
#import "RDLDatasetFieldsView.h"
#import "RDLInsertPalette.h"
#import "RDLPane.h"
#import "RDLFieldInspectorView.h"
#import "RDLPageGeometry.h"
#import "ThirdParty/DMTabBar/DMTabBar.h"
#import "ThirdParty/DMTabBar/DMTabBarItem.h"
#import <objc/runtime.h>
#import "RDLReportDesignerParts.h"

// Below this the split has nothing left to take the difference from and a pane
// collapses to nothing -- on this platform the canvas, on GNUstep the
// inspector, either way a window with a piece of itself missing and no way to
// get it back. So the window is not allowed to be smaller.
static const CGFloat kRDLCentrePaneMinimum = 320.0;
static const CGFloat kRDLWindowMinimumHeight = 480.0;

NSSize RDLReportDesignerMinimumSize(void) {
  return NSMakeSize(kRDLLeftPaneWidth + kRDLCentrePaneMinimum + kRDLRightPaneWidth,
                    kRDLWindowMinimumHeight);
}

// How many of a report's notes the opening message lists before it counts
// the rest.
static const NSUInteger kRDLOpeningNotesShown = 8;

// The class's methods are in four files: this one has making it, its view, the host's view of it and its commands; RDLReportDesignerSplit.m, RDLReportDesignerElements.m and RDLReportDesignerPanes.m the rest, as categories.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wincomplete-implementation"
#pragma clang diagnostic ignored "-Wprotocol"
@implementation RDLReportDesigner

// Text fields get an expression-aware field editor so `complete:` uses the
// RDL completion range (Cocoa's stock editor beeps on the empty partial word
// right after `Fields!`, which made completion a no-op on Mac).
- (id)fieldEditorForClient:(id)client {
  if (![client isKindOfClass:[NSTextField class]])
    return nil;
  if (![self isViewLoaded] || ![(NSView *)client isDescendantOf:[self view]])
    return nil;
  if (_fieldEditor == nil) {
    _fieldEditor = [[RDLExpressionFieldEditor alloc] initWithFrame:NSZeroRect];
    [_fieldEditor setFieldEditor:YES];
    [_fieldEditor setRichText:NO];
    // The stock field editor allows undo; a replacement must opt in or
    // Cmd+Z stops working in every text field of the window.
    [_fieldEditor setAllowsUndo:YES];
  }
  // One field editor serves every text field in the window, so clear its
  // typing history when it moves to a different control.
  [_fieldEditor resetTypingUndo];
  return _fieldEditor;
}

// What the host window's delegate returns from -windowWillReturnUndoManager:
// while this designer has focus. Cmd+Z reaches it only when no text field is
// being edited: a field editor is asked first and returns its own typing undo
// manager (see RDLExpressionFieldEditor), which is also what keeps AppKit from
// registering against a manager that groups explicitly.
- (NSUndoManager *)undoManager {
  return _context.document.undoManager;
}

- (instancetype)init {
  return [self initWithReport:nil];
}

- (instancetype)initWithReport:(RDLReport *)report {
  return [self initWithReport:report undoManager:nil];
}

- (instancetype)initWithReport:(RDLReport *)report undoManager:(NSUndoManager *)undoManager {
  RDLDocument *document = [[RDLDocument alloc] initWithReport:report ?: [RDLSamples blankReport]
                                                  undoManager:undoManager];
  return [self initWithContext:[[RDLEditingContext alloc] initWithDocument:document]];
}

- (instancetype)initWithContext:(RDLEditingContext *)context {
  self = [super initWithNibName:@"RDLReportDesigner" bundle:RDLKitUIBundle()];
  if (self) {
    // Set before -view forces the nib in: -setUpView hands the context to the
    // three custom views the XIB placed.
    _context = context;
    _embedsSidePanes = YES;
    _embedsGroupsPane = YES;
    _wasDirty = context.document.isDirty;
    [self view];
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self
           selector:@selector(documentDidChange:)
               name:RDLDocumentDidChangeNotification
             object:context.document];
    [nc addObserver:self
           selector:@selector(viewStateDidChange:)
               name:RDLViewStateDidChangeNotification
             object:context];
    [nc addObserver:self
           selector:@selector(selectionDidChange:)
               name:RDLSelectionDidChangeNotification
             object:context.selection];
    [self reloadUI];
  }
  return self;
}

// The split panes, the scroll views, the outline column and the +/- bar are
// all in RDLReportDesigner.xib. The custom views come out of it built but
// empty, so this is where the editing session reaches them.
- (void)loadView {
  [super loadView];
  [self setUpView];
}

- (void)setUpView {
  if ([[self view] isKindOfClass:[RDLDesignerRootView class]])
    ((RDLDesignerRootView *)[self view]).controller = self;
  _canvas.context = _context;
  _inspector.context = _context;
  _dataView.document = _context.document;
  _outlineSource = [[RDLOutlineDataSource alloc] initWithOutlineView:_outline
                                                             context:_context];
  // The tab bars come out of the XIB as empty DMTabBar views: it takes its
  // items in code, and its icons are drawn rather than loaded.
  [self buildTabBars];
  [self buildPanes];
  [self fillZoomControl];
  [self setDefaultPaneWidths];
  [self syncInspectorToSelection];
}

// The view has been put in a window: what reading the report noted is said
// then, once the window is on screen, not while it is being put there.
- (void)designerViewDidMoveToWindow {
  if ([[self view] window] != nil && !_presentedOpeningNotes) {
    [self performSelector:@selector(presentOpeningNotes) withObject:nil afterDelay:0];
    // The page from its top: a host that moved the editor from view to view
    // (hosted, or embedsSidePanes off) leaves the clip view wherever each
    // resize put it.
    [self performSelector:@selector(scrollCanvasToTop) withObject:nil afterDelay:0];
  }
}

- (void)scrollCanvasToTop {
  [[_canvasScroll documentView] scrollPoint:NSZeroPoint];
}

+ (NSString *)openingNotesForReport:(RDLReport *)report {
  NSArray<NSString *> *notes = report.warnings;
  if ([notes count] == 0)
    return nil;
  NSMutableArray<NSString *> *lines = [NSMutableArray array];
  for (NSString *note in notes) {
    if ([lines count] == kRDLOpeningNotesShown)
      break;
    NSString *sentence = [note length] ? [[[note substringToIndex:1] uppercaseString]
                                             stringByAppendingString:[note substringFromIndex:1]]
                                       : note;
    [lines addObject:[NSString stringWithFormat:@"• %@", sentence]];
  }
  if ([notes count] > kRDLOpeningNotesShown)
    [lines addObject:[NSString stringWithFormat:@"… and %lu more.",
                                                (unsigned long)([notes count] - kRDLOpeningNotesShown)]];
  return [lines componentsJoinedByString:@"\n"];
}

// What reading the report noted, said once, on a window someone can see.
- (void)presentOpeningNotes {
  NSString *notes = [RDLReportDesigner openingNotesForReport:_context.report];
  NSWindow *window = [[self view] window];
  if (_presentedOpeningNotes || notes == nil || ![window isVisible])
    return;
  _presentedOpeningNotes = YES;
  NSAlert *alert = [[NSAlert alloc] init];
  [alert setMessageText:@"Some of this report is kept as it was written"];
  [alert setInformativeText:notes];
  [alert addButtonWithTitle:@"OK"];
  [alert beginSheetModalForWindow:window completionHandler:nil];
}

// The outline mirrors the report tree, so it only needs rebuilding when the
// tree or the report itself changes -- not when an item property is tweaked,
// unless that property is the name or type the row displays.
- (void)documentDidChange:(NSNotification *)note {
  RDLChange *change = [note userInfo][RDLChangeKey];
  BOOL affectsTree = change.scope == RDLChangeScopeStructure ||
                     change.scope == RDLChangeScopeReport ||
                     [change affectsKeyPath:@"name"] || [change affectsKeyPath:@"type"];
  if (change.scope == RDLChangeScopeReport || [change affectsKeyPath:@"unit"])
    [self updateRulers];
  if (affectsTree)
    [self reloadUI];
  // The panes read the report itself, so they follow any change to it.
  [self reloadPanes];
  [self tellDelegateAboutChange];
}

// The host hears of every change, and of the report becoming dirty or clean.
- (void)tellDelegateAboutChange {
  id<RDLReportDesignerDelegate> delegate = self.delegate;
  if ([delegate respondsToSelector:@selector(reportDesignerDidChange:)])
    [delegate reportDesignerDidChange:self];
  BOOL dirty = [self isDirty];
  if (dirty != _wasDirty) {
    _wasDirty = dirty;
    if ([delegate respondsToSelector:@selector(reportDesigner:didChangeDirty:)])
      [delegate reportDesigner:self didChangeDirty:dirty];
  }
}

// Zoom is view state, not a document change; it arrives on its own notice.
- (void)viewStateDidChange:(NSNotification *)note {
  RDL_UNUSED(note);
  [self syncZoomControl];
  [self updateRulers];
}

- (void)selectionDidChange:(NSNotification *)note {
  RDL_UNUSED(note);
  [_outlineSource syncSelection];
  [self syncCentreToSelection];
  [self syncInspectorToSelection];
}

// The centre shows whatever is being edited rather than drawn -- a dataset or
// a data source -- and otherwise the report itself. Which one is the
// selection's answer, so selecting an element in the outline or on the canvas
// hands the centre back without anyone having to remember to.
- (void)syncCentreToSelection {
  RDLSelection *selection = _context.selection;
  BOOL dataset = selection.scope == RDLSelectionScopeDataSet ||
                 selection.scope == RDLSelectionScopeDatasetField;
  BOOL source = selection.scope == RDLSelectionScopeDataSource;

  _datasetFields.dataSet = dataset ? selection.dataSet : nil;
  [self showDatasetFields:dataset];
  _dataSourceView.dataSource = source ? selection.dataSource : nil;

  NSString *showing = [[_centerTabView selectedTabViewItem] identifier];
  if (dataset)
    [self showCentreTab:2];
  else if (source)
    [self showCentreTab:3];
  else if ([showing isEqualToString:@"dataset"] || [showing isEqualToString:@"dataSource"])
    [self centerModeChanged:nil];  // back to whatever Preview/Source says
}

- (void)dealloc {
  [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)reloadUI {
  [_outlineSource reload];
}

#pragma mark - The inspectors

// Made when first wanted, here because they keep what they made in the
// properties' own variables.
- (RDLInspectorView *)reportInspector {
  if (_reportInspector == nil && self.reportInspectorHost != nil) {
    _reportInspector = [[RDLInspectorView alloc] initWithFrame:[self.reportInspectorHost bounds]
                                                       context:self.context];
    _reportInspector.shows = RDLInspectorShowsReport;
    // The report's own settings stack past the bottom of any pane -- the
    // paper, its margins, its columns, the language, the code -- so this one
    // scrolls.
    RDLFillHostScrolling(self.reportInspectorHost, _reportInspector);
    [_reportInspector reload];
  }
  return _reportInspector;
}

// How what is selected looks: the same sections, in the tab that is for them,
// so a font or a padding is not hunted for among what a thing is.
- (RDLInspectorView *)styleInspector {
  if (_styleInspector == nil && self.styleInspectorHost != nil) {
    _styleInspector = [[RDLInspectorView alloc] initWithFrame:[self.styleInspectorHost bounds]
                                                      context:self.context];
    _styleInspector.shows = RDLInspectorShowsStyle;
    RDLFillHostScrolling(self.styleInspectorHost, _styleInspector);
    [_styleInspector reload];
  }
  return _styleInspector;
}

// Brings the inspectors made so far up to date, leaving unmade the ones not
// yet wanted.
- (void)reloadBuiltInspectors {
  [_reportInspector reload];
  [_styleInspector reload];
}

#pragma mark - The host's view of it

- (RDLReport *)report {
  return _context.report;
}

- (BOOL)loadData:(NSData *)data baseURL:(NSURL *)baseURL error:(NSError **)error {
  NSString *xml = data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : nil;
  if (xml == nil) {
    if (error)
      *error = [NSError errorWithDomain:@"RDLReportDesigner" code:1 userInfo:@{
        NSLocalizedDescriptionKey : @"The report is not UTF-8 text."
      }];
    return NO;
  }
  RDLReport *report = [RDLParser reportFromXMLString:xml error:error];
  if (report == nil)
    return NO;
  [self loadReport:report baseURL:baseURL];
  return YES;
}

- (BOOL)loadURL:(NSURL *)url error:(NSError **)error {
  NSData *data = [NSData dataWithContentsOfURL:url options:0 error:error];
  if (data == nil)
    return NO;
  // The file itself, so that relative names resolve beside it.
  return [self loadData:data baseURL:url error:error];
}

- (void)loadReport:(RDLReport *)report baseURL:(NSURL *)baseURL {
  if (report == nil)
    return;
  // RDLDocument resolves against the folder of the file it names: a folder
  // given as such is named by a file inside it.
  [_context.document loadReport:report originURL:[self originForBaseURL:baseURL]];
  _presentedOpeningNotes = NO;
  _wasDirty = NO;
  if ([[self view] window] != nil)
    [self performSelector:@selector(presentOpeningNotes) withObject:nil afterDelay:0];
}

- (NSURL *)originForBaseURL:(NSURL *)baseURL {
  if (baseURL == nil)
    return nil;
  NSNumber *isDirectory = nil;
  [baseURL getResourceValue:&isDirectory forKey:NSURLIsDirectoryKey error:NULL];
  if ([isDirectory boolValue] || [[baseURL absoluteString] hasSuffix:@"/"])
    return [baseURL URLByAppendingPathComponent:@"report.rdl"];
  return baseURL;
}

- (NSURL *)baseURL {
  return [_context.document baseURL];
}

- (void)setBaseURL:(NSURL *)baseURL {
  _context.document.originURL = [self originForBaseURL:baseURL];
}

- (NSString *)RDLString {
  return [_context.document XMLString];
}

- (NSData *)RDLData {
  return [[self RDLString] dataUsingEncoding:NSUTF8StringEncoding];
}

- (BOOL)isDirty {
  return _context.document.isDirty;
}

- (void)markSaved {
  _context.document.dirty = NO;
  [self tellDelegateAboutChange];
}

- (id<RDLReportDataSource>)dataSource {
  return _context.document.dataSource;
}

- (void)setDataSource:(id<RDLReportDataSource>)dataSource {
  _context.document.dataSource = dataSource;
}

#pragma mark - The parts

- (NSView *)editorPane {
  return _centerPane;
}

- (NSView *)navigatorPane {
  return _leftPane;
}

- (NSView *)inspectorPane {
  return _rightPane;
}

- (NSView *)groupsPane {
  return _groupsHost;
}

- (BOOL)embedsSidePanes {
  return _embedsSidePanes;
}

// Without the side panes the split has nothing to divide: the editor takes
// its place, and the panes are the host's to put where it likes.
- (void)setEmbedsSidePanes:(BOOL)embeds {
  if (embeds == _embedsSidePanes)
    return;
  _embedsSidePanes = embeds;
  NSRect frame = [_split frame];
  if (!embeds) {
    [_leftPane removeFromSuperview];
    [_rightPane removeFromSuperview];
    [_centerPane removeFromSuperview];
    [_split removeFromSuperview];
    [_centerPane setFrame:frame];
    [_centerPane setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    [[self view] addSubview:_centerPane];
    return;
  }
  for (NSView *pane in @[ _leftPane, _centerPane, _rightPane ]) {
    [pane removeFromSuperview];
    [_split addSubview:pane];
  }
  [_split setFrame:[_centerPane frame]];
  [[self view] addSubview:_split];
  [_split adjustSubviews];
  [self setDefaultPaneWidths];
}

- (BOOL)embedsGroupsPane {
  return _embedsGroupsPane;
}

- (void)setEmbedsGroupsPane:(BOOL)embeds {
  if (embeds == _embedsGroupsPane)
    return;
  _embedsGroupsPane = embeds;
  if (!embeds) {
    [_groupsHost removeFromSuperview];
    [_centerSplit adjustSubviews];
    return;
  }
  [_groupsHost removeFromSuperview];
  [_centerSplit addSubview:_groupsHost];
  [_centerSplit adjustSubviews];
  [self setGroupsPaneHeight:kRDLGroupsPaneHeight];
}

#pragma mark - Hosted

// A page of a side pane as a part of the host's: its view, which the tab view
// item gives up for an empty one -- the tab view selecting the item again
// (the designer's own selection does) would otherwise take it back from
// wherever the host has put it.
static NSViewController *RDLTakePage(NSTabViewItem *item, NSString *title) {
  NSViewController *part = [[NSViewController alloc] init];
  part.view = [item view];
  part.title = title;
  [item setView:[[NSView alloc] initWithFrame:[[item view] frame]]];
  return part;
}

- (BOOL)isHosted {
  return _hosted;
}

- (void)setHosted:(BOOL)hosted {
  if (!hosted || _hosted)
    return;
  _hosted = YES;
  self.embedsSidePanes = NO;
  self.embedsGroupsPane = NO;

  // The navigator: Outline and Datasets; the palette the host's library, the
  // problems the host's to list.
  NSTabViewItem *insert = [_leftTabView tabViewItemAtIndex:2];
  _insertController = RDLTakePage(insert, @"Insert");
  [_leftTabView selectTabViewItemAtIndex:0];
  while ([_leftTabView numberOfTabViewItems] > 2)
    [_leftTabView removeTabViewItem:[_leftTabView tabViewItemAtIndex:2]];
  RDLFillTabBar(_leftTabBar, self, @selector(leftTabChanged:), 0, _leftTabView);

  // The inspectors, each built now: a host's tab shows it without the
  // designer hearing the tab chosen.
  [self reportInspector];
  [self styleInspector];
  NSMutableArray *inspectors = [NSMutableArray array];
  for (NSTabViewItem *page in [_rightTabView tabViewItems])
    [inspectors addObject:RDLTakePage(page, [page label])];
  _inspectorControllers = [inspectors copy];

  _groupsController = [[NSViewController alloc] init];
  _groupsController.view = _groupsHost;
  _groupsController.title = @"Groups";

  // The report shown, never its source: the host's text is that.
  [_centerMode setHidden:YES];
  [self showCentreTab:0];
}

- (NSArray<NSViewController *> *)inspectorControllers {
  return _inspectorControllers ?: @[];
}

- (NSViewController *)insertController {
  return _insertController;
}

- (NSViewController *)groupsController {
  return _groupsController;
}

#pragma mark - Commands

+ (NSArray<RDLReportDesignerCommand *> *)commands {
  static NSArray *commands = nil;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    // RDLReportDesignerCommands.xib's menu: a submenu a group.
    NSNib *nib = [[NSNib alloc] initWithNibNamed:@"RDLReportDesignerCommands" bundle:RDLKitUIBundle()];
    // An owner the XIB does not use: GNUstep will not load one without.
    NSObject *owner = [[NSObject alloc] init];
    NSArray *objects = nil;
    if (![nib instantiateWithOwner:owner topLevelObjects:&objects])
      objects = @[];
    NSMutableArray *built = [NSMutableArray array];
    for (id object in objects) {
      if (![object isKindOfClass:[NSMenu class]])
        continue;
      for (NSMenuItem *group in [(NSMenu *)object itemArray])
        for (NSMenuItem *item in [[group submenu] itemArray])
          [built addObject:[[RDLReportDesignerCommand alloc] initWithGroup:[group title]
                                                                     title:[item title]
                                                                    action:[item action]
                                                             keyEquivalent:[item keyEquivalent] ?: @""
                                                             modifierMask:[[item keyEquivalent] length]
                                                                               ? [item keyEquivalentModifierMask]
                                                                               : 0]];
    }
    commands = [built copy];
  });
  return commands;
}

// The commands this controller performs itself, rather than the canvas: what
// its view answers for it in the responder chain.
+ (BOOL)performsCommand:(SEL)action {
  static NSSet *own = nil;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    own = [NSSet setWithObjects:@"addElement:", @"removeElement:", @"delete:", @"showPreview:",
                                @"preview:", @"exportPDF:", @"exportHTML:", @"printReport:",
                                @"zoomIn:", @"zoomOut:", @"toggleGrid:", @"toggleGroupsPane:",
                                @"editSubreport:", @"validateUserInterfaceItem:",
                                @"validateMenuItem:", @"validateToolbarItem:", nil];
  });
  return action != NULL && [own containsObject:NSStringFromSelector(action)];
}

- (BOOL)performCommand:(SEL)action {
  if (action == NULL)
    return NO;
  NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:@"" action:action keyEquivalent:@""];
  id target = nil;
  BOOL enabled = NO;
  if ([_canvas respondsToSelector:action]) {
    target = _canvas;
    enabled = [_canvas validateMenuItem:item];
  } else if ([RDLReportDesigner performsCommand:action] && [self respondsToSelector:action]) {
    target = self;
    enabled = [self validateUserInterfaceItem:item];
  }
  if (target == nil || !enabled)
    return NO;
  return [NSApp sendAction:action to:target from:item];
}

- (BOOL)selectItemNamed:(NSString *)name {
  RDLBand *band = nil;
  RDLItem *item = [name length] ? [_context.report itemNamed:name inBand:&band] : nil;
  if (item == nil)
    return NO;
  for (NSString *key in [RDLReport bandKeys])
    if ([_context.report bandWithKey:key] == band) {
      [_context.selection selectItem:item inBandWithKey:key];
      return YES;
    }
  return NO;
}

- (NSString *)selectedItemName {
  return [_context selectedItem].name;
}

- (void)preview:(id)sender {
  [self showPreview:sender];
}

- (void)delete:(id)sender {
  RDL_UNUSED(sender);
  [_context deleteSelectedItem];
}

- (void)exportHTML:(id)sender {
  RDL_UNUSED(sender);
  [self exportUsingBackend:[_context.document exportBackendForPathExtension:@"html"]];
}

// The report printed, page for page as it exports -- not the canvas.
- (void)printReport:(id)sender {
  RDL_UNUSED(sender);
  NSPrintOperation *operation = [_context.document printOperationWithSettings:@{} error:NULL];
  if (operation == nil)
    return;
  NSWindow *window = [[self view] window];
  if (window != nil)
    [operation runOperationModalForWindow:window delegate:nil didRunSelector:NULL contextInfo:NULL];
  else
    [operation runOperation];
}

- (void)zoomIn:(id)sender {
  RDL_UNUSED(sender);
  [_context zoomIn];
}

- (void)zoomOut:(id)sender {
  RDL_UNUSED(sender);
  [_context zoomOut];
}

- (void)toggleGrid:(id)sender {
  RDL_UNUSED(sender);
  [_context toggleGrid];
}

- (BOOL)validateUserInterfaceItem:(id<NSValidatedUserInterfaceItem>)item {
  SEL action = [item action];
  NSMenuItem *menuItem = [(id)item isKindOfClass:[NSMenuItem class]] ? (NSMenuItem *)item : nil;
  if (sel_isEqual(action, @selector(toggleGroupsPane:))) {
    [menuItem setState:[self groupsPaneIsShowing] ? NSOnState : NSOffState];
    return _embedsGroupsPane;
  }
  if (sel_isEqual(action, @selector(toggleGrid:))) {
    [menuItem setState:_context.showsGrid ? NSOnState : NSOffState];
    return YES;
  }
  if (sel_isEqual(action, @selector(delete:)) || sel_isEqual(action, @selector(removeElement:)))
    return [_context selectedItem] != nil;
  if (sel_isEqual(action, @selector(editSubreport:)))
    return [[_context selectedItem] isKindOfClass:[RDLSubreport class]];
  if (sel_isEqual(action, @selector(addElement:)))
    return [[_context allowedElementKinds] count] > 0;
  if (sel_isEqual(action, @selector(zoomIn:)))
    return _context.zoom < RDLMaximumZoom - 0.001;
  if (sel_isEqual(action, @selector(zoomOut:)))
    return _context.zoom > RDLMinimumZoom + 0.001;
  return YES;
}

- (BOOL)validateMenuItem:(NSMenuItem *)item {
  return [self validateUserInterfaceItem:item];
}

- (BOOL)validateToolbarItem:(NSToolbarItem *)item {
  return [self validateUserInterfaceItem:(id<NSValidatedUserInterfaceItem>)item];
}

@end
#pragma clang diagnostic pop

@implementation RDLReportDesignerCommand

- (instancetype)initWithGroup:(NSString *)group
                        title:(NSString *)title
                       action:(SEL)action
                keyEquivalent:(NSString *)keyEquivalent
                 modifierMask:(NSUInteger)modifierMask {
  self = [super init];
  if (self) {
    _group = [group copy];
    _title = [title copy];
    _action = action;
    _keyEquivalent = [keyEquivalent copy];
    _keyEquivalentModifierMask = modifierMask;
  }
  return self;
}

- (NSString *)description {
  return [NSString stringWithFormat:@"<%@ %@ %@>", _group, _title, NSStringFromSelector(_action)];
}

@end

// The designer's view, and its place in the responder chain: whatever has
// focus inside the designer reaches the designer's commands through it, on
// both platforms -- AppKit puts a view controller in the chain only on macOS,
// and gnustep-gui not at all. Undo asked of a view inside it is the designer's.
@implementation RDLDesignerRootView

- (BOOL)respondsToSelector:(SEL)selector {
  if ([super respondsToSelector:selector])
    return YES;
  return [RDLReportDesigner performsCommand:selector] && self.controller != nil;
}

- (id)forwardingTargetForSelector:(SEL)selector {
  if ([RDLReportDesigner performsCommand:selector] && self.controller != nil)
    return self.controller;
  return [super forwardingTargetForSelector:selector];
}

- (NSUndoManager *)undoManager {
  return [self.controller undoManager] ?: [super undoManager];
}

- (void)viewDidMoveToWindow {
  [super viewDidMoveToWindow];
  [self.controller designerViewDidMoveToWindow];
}

@end
