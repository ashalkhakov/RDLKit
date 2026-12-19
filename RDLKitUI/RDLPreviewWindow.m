/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLPreviewWindow.h"
#import "RDLKitUIBundle.h"
#import "RDLDocument.h"
#import "RDLEditingContext.h"
#import "RDLPane.h"
#import "RDLRenderInputsEditor.h"

@interface RDLPreviewWindow () <NSWindowDelegate>
@property (nonatomic, strong) IBOutlet NSWindow *window;
@property (nonatomic, strong) IBOutlet RDLView *view;
@property (nonatomic, strong) IBOutlet NSScrollView *scroll;
@property (nonatomic, strong) IBOutlet NSTextField *pageLabel;
@property (nonatomic, strong) IBOutlet NSTextField *notesLabel;
@property (nonatomic, strong) IBOutlet NSButton *inputsButton;
@end

@implementation RDLPreviewWindow {
  RDLEditingContext *_context;
  // Remembered, not derived from scroll position: the last pages are shorter than the window.
  NSUInteger _page;
  // So the scroll that follows isn't read back as the reader's.
  BOOL _scrollingThere;
}

- (instancetype)initWithContext:(RDLEditingContext *)context {
  self = [super init];
  if (self == nil)
    return nil;
  _context = context;
  NSNib *nib = [[NSNib alloc] initWithNibNamed:@"RDLPreviewWindow"
                                        bundle:RDLKitUIBundle()];
  if (![nib instantiateWithOwner:self topLevelObjects:NULL])
    return nil;
  RDLOwnWindow(_window);
  NSClipView *clip = [_scroll contentView];
  [clip setPostsBoundsChangedNotifications:YES];
  [[NSNotificationCenter defaultCenter] addObserver:self
                                           selector:@selector(scrolled:)
                                               name:NSViewBoundsDidChangeNotification
                                             object:clip];
  [self sayWhereWeAre];
  return self;
}

#pragma mark - Asking for the parameters

// Parameters and data documents are asked for in a panel: a bar can't hold seven or eight, and GNUstep didn't draw the hand-placed button.
- (void)syncInputsButton {
  BOOL any = [_context.report.parameters count] > 0 || [_context.report.dataSources count] > 0;
  [_inputsButton setHidden:!any];
  [_inputsButton setToolTip:[self inputsSummary]];
}

- (NSString *)inputsSummary {
  return [_context.document renderInputsSummary];
}

// Cancel changes nothing, so nothing is rendered again.
- (void)editInputs:(id)sender {
  RDL_UNUSED(sender);
  if ([RDLRenderInputsEditor runForContext:_context])
    [self refresh];
}

- (void)dealloc {
  [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - Rendering

- (void)show {
  [self refresh];
  [_window makeKeyAndOrderFront:nil];
}

- (void)refresh {
  NSUInteger was = [self pageIndex];
  RDLDocument *document = _context.document;
  [self syncInputsButton];
  // Remote documents only if this document was already allowed to fetch them.
  NSArray<NSString *> *notes = nil;
  [document bindDataSourcesFetchingRemote:document.fetchesRemoteDocuments notes:&notes error:NULL];
  _notes = [[notes componentsJoinedByString:@"  "] copy] ?: @"";
  [_notesLabel setStringValue:_notes];

  _view.report = _context.report;
  _view.paramValues = [document suppliedParameters];
  _view.documentBinder = [document dataBinder];
  _view.userLanguage = document.previewLanguage;
  [_view reloadLayout];
  self.pageIndex = was;
  [self sayWhereWeAre];
}

#pragma mark - Walking through it

- (NSUInteger)pageCount {
  return [_view.pages count];
}

- (NSUInteger)pageIndex {
  NSUInteger count = [self pageCount];
  return count ? MIN(_page, count - 1) : 0;
}

- (void)setPageIndex:(NSUInteger)pageIndex {
  if ([self pageCount] == 0)
    return;
  NSUInteger to = MIN(pageIndex, [self pageCount] - 1);
  _page = to;
  NSRect page = [_view rectOfPageAtIndex:to];
  _scrollingThere = YES;
  // Scrolling the page's rect into view would leave a tall page showing its bottom.
  [_view scrollPoint:NSMakePoint(0, NSMinY(page))];
  [_scroll reflectScrolledClipView:[_scroll contentView]];
  _scrollingThere = NO;
  [self sayWhereWeAre];
}

- (void)scrolled:(NSNotification *)note {
  RDL_UNUSED(note);
  if (_scrollingThere)
    return;
  _page = [_view indexOfPageAtY:NSMinY([_view visibleRect])];
  [self sayWhereWeAre];
}

- (NSString *)status {
  return [_pageLabel stringValue];
}

- (void)sayWhereWeAre {
  NSUInteger count = [self pageCount];
  [_pageLabel setStringValue:count ? [NSString stringWithFormat:@"Page %lu of %lu",
                                                                (unsigned long)[self pageIndex] + 1,
                                                                (unsigned long)count]
                                   : @"No pages."];
}

- (void)goToFirstPage:(id)sender {
  RDL_UNUSED(sender);
  self.pageIndex = 0;
}

- (void)goToPreviousPage:(id)sender {
  RDL_UNUSED(sender);
  NSUInteger at = [self pageIndex];
  self.pageIndex = at > 0 ? at - 1 : 0;
}

- (void)goToNextPage:(id)sender {
  RDL_UNUSED(sender);
  self.pageIndex = [self pageIndex] + 1;
}

- (void)goToLastPage:(id)sender {
  RDL_UNUSED(sender);
  self.pageIndex = [self pageCount] ? [self pageCount] - 1 : 0;
}

#pragma mark - Printing

// NSDocument's print, which the File menu and Cmd-P also reach.
- (void)printReport:(id)sender {
  [_context.document printDocument:sender];
}

@end
