/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLDatasetNavigator.h"
#import "RDLEditingContext.h"
#import "RDLEditor.h"
#import "RDLKit.h"
#import "RDLPane.h"
#import "RDLToolbarIcons.h"

@interface RDLDatasetNavigator () <NSTableViewDataSource, NSTableViewDelegate>
@property (nonatomic, strong) IBOutlet NSView *content;
@property (nonatomic, strong) IBOutlet NSTableView *table;
@property (nonatomic, strong) IBOutlet NSButton *addButton;
@property (nonatomic, strong) IBOutlet NSButton *removeButton;
@end

@implementation RDLDatasetNavigator {
  RDLEditingContext *_context;
  // On GNUstep -selectRowIndexes: notifies the delegate even when nothing changed, which switched panes mid-reload.
  BOOL _reselecting;
}

- (void)selectRow:(NSUInteger)row {
  _reselecting = YES;
  [_table selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
  _reselecting = NO;
}

- (instancetype)initWithFrame:(NSRect)frame context:(RDLEditingContext *)context {
  self = [super initWithFrame:frame];
  if (self == nil)
    return nil;
  _context = context;
  if (!RDLLoadPaneNib(self, @"RDLDatasetNavigator"))
    return nil;
  RDLFillHost(self, _content);
  RDLSetToolbarIcon(_addButton, RDLToolbarGlyphAdd);
  RDLSetToolbarIcon(_removeButton, RDLToolbarGlyphRemove);
  // Selection-change doesn't fire for a click on the selected row, so the XIB also connects -rowClicked:.
  [_table setAllowsEmptySelection:YES];
  return self;
}

- (RDLDataSet *)selectedDataSet {
  NSInteger row = [_table selectedRow];
  NSArray *sets = _context.report.dataSets;
  return (row >= 0 && row < (NSInteger)[sets count]) ? sets[(NSUInteger)row] : nil;
}

- (void)reload {
  RDLDataSet *was = [self selectedDataSet];
  [_table reloadData];
  NSUInteger i = was ? [_context.report.dataSets indexOfObject:was] : NSNotFound;
  if (i != NSNotFound)
    [self selectRow:i];
}

#pragma mark - Adding and removing

// A dataset needs a data source first (MS-RDL's Query/DataSourceName), the order Report Builder enforces.
- (BOOL)canAddDataSet {
  return [_context.report.dataSources count] > 0;
}

- (void)addDataSet:(id)sender {
  (void)sender;
  if (![self canAddDataSet]) {
    // The window owns the question and the data-source navigator; a pane running its own modal couldn't be checked.
    if ([_delegate respondsToSelector:@selector(datasetNavigatorNeedsDataSource:)])
      [_delegate datasetNavigatorNeedsDataSource:self];
    if (![self canAddDataSet])
      return;
  }
  RDLDataSet *ds = [_context.report newDataSet];
  [_context.editor addDataSet:ds];
  [self reload];
  NSUInteger i = [_context.report.dataSets indexOfObject:ds];
  if (i != NSNotFound) {
    // Adding is choosing, so this selection is announced.
    [self selectRow:i];
    [_delegate datasetNavigator:self didSelectDataSet:ds];
  }
}

- (void)removeDataSet:(id)sender {
  (void)sender;
  RDLDataSet *ds = [self selectedDataSet];
  if (ds == nil)
    return;
  [_context.editor removeDataSet:ds];
  [self reload];
}

#pragma mark - Table

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
  (void)tableView;
  return (NSInteger)[_context.report.dataSets count];
}

- (id)tableView:(NSTableView *)tableView
    objectValueForTableColumn:(NSTableColumn *)column
                          row:(NSInteger)row {
  (void)tableView;
  (void)column;
  NSArray *sets = _context.report.dataSets;
  if (row < 0 || row >= (NSInteger)[sets count])
    return @"";
  RDLDataSet *ds = sets[(NSUInteger)row];
  NSUInteger fields = [ds.fields count];
  return [NSString stringWithFormat:@"%@  (%lu %@)", ds.name ?: @"",
                                    (unsigned long)fields,
                                    fields == 1 ? @"field" : @"fields"];
}

- (void)rowClicked:(id)sender {
  (void)sender;
  [_delegate datasetNavigator:self didSelectDataSet:[self selectedDataSet]];
}

- (void)tableViewSelectionDidChange:(NSNotification *)note {
  (void)note;
  if (_reselecting)
    return;
  [_delegate datasetNavigator:self didSelectDataSet:[self selectedDataSet]];
}

@end
