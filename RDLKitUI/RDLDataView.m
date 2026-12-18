#import "RDLDataView.h"
#import "RDLChange.h"
#import "RDLDocument.h"
#import "RDLKit.h"
#import "RDLParameterPrompts.h"
#import "RDLPane.h"

// The pane lays out downwards from the top, so the view it lays out into has
// to agree about which way is down. Without this the stack is an ordinary
// view, y grows upwards inside it, and the first thing added -- the
// Parameters heading -- ends up at the bottom with everything above it in
// reverse.
@interface RDLFlippedStack : NSView
@end

@implementation RDLFlippedStack
- (BOOL)isFlipped {
  return YES;
}
@end

// RDLDataView.xib holds the stack, its headings and what each says when there
// is nothing under it, and a prototype of each line a dataset has.
@interface RDLDataView ()
@property (nonatomic, strong) IBOutlet NSView *stack;
@property (nonatomic, strong) IBOutlet NSTextField *parametersHeading;
@property (nonatomic, strong) IBOutlet NSTextField *noParametersLabel;
@property (nonatomic, strong) IBOutlet NSTextField *dataHeading;
@property (nonatomic, strong) IBOutlet NSTextField *noDataSetsLabel;
@property (nonatomic, strong) IBOutlet NSTextField *dataSetLinePrototype;
@property (nonatomic, strong) IBOutlet NSTextField *dataSetSourcePrototype;
@end

@implementation RDLDataView {
  BOOL _reloading;
  // The prompts, which are a view of their own because the preview's bar asks
  // the same question this pane does.
  RDLParameterPrompts *_prompts;
  // The lines made for the datasets last time, taken away on a reload.
  NSMutableArray<NSView *> *_dataSetLines;
}

- (instancetype)initWithFrame:(NSRect)frame document:(RDLDocument *)document {
  self = [super initWithFrame:frame];
  if (self)
    [self setDocument:document];
  return self;
}

- (void)setDocument:(RDLDocument *)document {
  if (_document == document)
    return;
  // Only what this pane observes: a blanket removal also takes the
  // registrations its text views and fields made for it as their
  // delegate, and their -textDidChange: and -controlText... never came.
  [[NSNotificationCenter defaultCenter] removeObserver:self name:RDLDocumentDidChangeNotification object:nil];
  _document = document;
  if (_stack == nil && RDLLoadPaneNib(self, @"RDLDataView")) {
    [_stack setFrameOrigin:NSZeroPoint];
    [self addSubview:_stack];
    _dataSetLines = [NSMutableArray array];
  }
  if (_prompts == nil) {
    __weak RDLDataView *weakSelf = self;
    _prompts = [[RDLParameterPrompts alloc] initWithFrame:NSMakeRect(0, 0, 240, 0) document:nil];
    _prompts.whenValueGiven = ^{
      // What a query read may have changed with the value, so the whole pane
      // is built again and not only the prompts.
      [weakSelf reload];
    };
  }
  _prompts.document = document;
  if (document == nil)
    return;
  [[NSNotificationCenter defaultCenter] addObserver:self
                                           selector:@selector(documentDidChange:)
                                               name:RDLDocumentDidChangeNotification
                                             object:document];
  [self reload];
}

// This pane shows parameters and datasets only, so an item or band edit is
// none of its business. Rebuilding on every change is what made the old
// design need re-entrancy guards everywhere.
- (void)documentDidChange:(NSNotification *)note {
  // Our own edit: the controls already show what was just written, and the
  // one being used has to survive the writing.
  if (_prompts.applying)
    return;
  RDLChange *change = [note userInfo][RDLChangeKey];
  if (change.scope == RDLChangeScopeReport || change.scope == RDLChangeScopeData)
    [self reload];
}

- (void)dealloc {
  [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (BOOL)isFlipped {
  return YES;
}

// Puts `view` at the left margin, `y` down, and says how far down it ends.
static CGFloat RDLPlaceLine(NSView *view, CGFloat y, CGFloat advance) {
  [view setFrameOrigin:NSMakePoint(NSMinX([view frame]), y)];
  return y + advance;
}

- (NSTextField *)dataSetLineFrom:(NSTextField *)prototype saying:(NSString *)text {
  NSTextField *line = RDLCopyOfPrototype(prototype);
  [line setStringValue:text];
  [_stack addSubview:line];
  [_dataSetLines addObject:line];
  return line;
}

- (void)reload {
  // Not a notification guard: tearing down the subviews below can end an
  // active field edit, which calls back into -paramChanged: mid-rebuild.
  if (_reloading || _stack == nil)
    return;
  _reloading = YES;
  for (NSView *v in _dataSetLines)
    [v removeFromSuperview];
  [_dataSetLines removeAllObjects];
  [_prompts removeFromSuperview];
  RDLReport *report = _document.report;
  CGFloat y = RDLPlaceLine(_parametersHeading, 8, 20);
  CGFloat asked = [_prompts reload];
  BOOL noneAsked = [_prompts askedCount] == 0;
  [_noParametersLabel setHidden:!noneAsked];
  if (noneAsked) {
    [_noParametersLabel setStringValue:[report.parameters count] ? @"This report asks for no parameters."
                                                                 : @"No parameters on this report."];
    y = RDLPlaceLine(_noParametersLabel, y, 22);
  } else {
    [_prompts setFrameOrigin:NSMakePoint(0, y)];
    [_stack addSubview:_prompts];
    y += asked;
  }
  y += 8;
  // What the report will read, and what it has read: a summary, not an editor.
  // Datasets and the sources they come from are set up in the designer's own
  // panes; here they are the inputs a render is about to use, and the only
  // thing to say about them is whether they have any rows yet.
  y = RDLPlaceLine(_dataHeading, y, 20);
  [_noDataSetsLabel setHidden:[report.dataSets count] > 0];
  if ([report.dataSets count] == 0)
    y = RDLPlaceLine(_noDataSetsLabel, y, 22);
  for (RDLDataSet *ds in report.dataSets) {
    NSString *count = [NSString stringWithFormat:@"%@  ·  %lu row%@", ds.name ?: @"",
                                                 (unsigned long)[ds.rows count], [ds.rows count] == 1 ? @"" : @"s"];
    y = RDLPlaceLine([self dataSetLineFrom:_dataSetLinePrototype saying:count], y, 18);
    RDLDataSource *source = [report dataSourceNamed:ds.dataSourceName];
    NSString *from = source == nil
                         ? ([ds.dataSourceName length]
                                ? [NSString stringWithFormat:@"no data source named '%@'",
                                                             ds.dataSourceName]
                                : @"rows supplied in code")
                         : [NSString stringWithFormat:@"%@ · %@", source.dataProvider ?: @"",
                                                      source.connectString ?: @""];
    NSTextField *detail = [self dataSetLineFrom:_dataSetSourcePrototype saying:from];
    [detail setToolTip:from];
    y = RDLPlaceLine(detail, y, 20);
  }
  [_stack setFrame:NSMakeRect(0, 0, NSWidth(self.bounds), MAX(y + 12, NSHeight(self.bounds)))];
  [self setFrameSize:_stack.frame.size];
  _reloading = NO;
}

#pragma mark - The prompts, driven from outside

- (void)paramChanged:(NSControl *)sender {
  [_prompts paramChanged:sender];
}

- (void)severalValuesChanged:(id)sender {
  [_prompts severalValuesChanged:sender];
}

- (void)controlTextDidChange:(NSNotification *)note {
  [_prompts controlTextDidChange:note];
}

@end
