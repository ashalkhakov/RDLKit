#import "RDLDataView.h"
#import "RDLChange.h"
#import "RDLDocument.h"
#import "RDLKit.h"
#import "RDLParameterPrompts.h"
#import "RDLPane.h"

// Flipped, laying out top-down.
@interface RDLFlippedStack : NSView
@end

@implementation RDLFlippedStack
- (BOOL)isFlipped {
  return YES;
}
@end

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
  // A view of their own: the preview's bar asks the same.
  RDLParameterPrompts *_prompts;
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
  // Only this name: a blanket removal also dropped the registrations its fields made for it as delegate.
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
      // A query may have changed with the value, so the whole pane rebuilds.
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

// Ignores item and band edits; rebuilding on every change needed re-entrancy guards everywhere.
- (void)documentDidChange:(NSNotification *)note {
  // Our own edit: the control in use must survive.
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
  // Not a notification guard: tearing down subviews can end a field edit, which calls -paramChanged: mid-rebuild.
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
