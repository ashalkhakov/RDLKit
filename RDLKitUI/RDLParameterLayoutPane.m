/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLParameterLayoutPane.h"
#import "RDLParameterGridView.h"
#import "RDLDocument.h"
#import "RDLEditingContext.h"
#import "RDLEditor.h"
#import "RDLPane.h"
#import "RDLSelection.h"
#import "RDLKit.h"
#import <objc/runtime.h>

@interface RDLParameterLayoutPane () <RDLParameterGridViewDelegate>
@property (nonatomic, strong) IBOutlet NSView *content;
@property (nonatomic, strong) IBOutlet NSTextField *headingLabel;
@property (nonatomic, strong) IBOutlet NSScrollView *gridScroll;
@property (nonatomic, readwrite, strong) IBOutlet RDLParameterGridView *grid;
@end

@implementation RDLParameterLayoutPane

- (instancetype)initWithFrame:(NSRect)frame context:(RDLEditingContext *)context {
  self = [super initWithFrame:frame];
  if (self == nil)
    return nil;
  if (!RDLLoadPaneNib(self, @"RDLParameterLayoutPane"))
    return nil;
  RDLFillHost(self, _content);
  self.context = context;
  return self;
}

- (void)dealloc {
  [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)setContext:(RDLEditingContext *)context {
  if (_context == context)
    return;
  NSNotificationCenter *centre = [NSNotificationCenter defaultCenter];
  [centre removeObserver:self name:RDLDocumentDidChangeNotification object:nil];
  [centre removeObserver:self name:RDLSelectionDidChangeNotification object:nil];
  _context = context;
  if (context != nil) {
    [centre addObserver:self selector:@selector(reload) name:RDLDocumentDidChangeNotification object:context.document];
    [centre addObserver:self selector:@selector(showSelection) name:RDLSelectionDidChangeNotification object:context.selection];
  }
  [self reload];
}

- (CGFloat)fittingHeight {
  return NSHeight([_content frame]) - NSHeight([_gridScroll frame]) + [_grid fittingHeight] + 2;
}

- (void)reload {
  RDLReport *report = _context.report;
  NSMutableSet<NSString *> *hidden = [NSMutableSet set];
  for (RDLParameter *p in report.parameters)
    if (p.hidden)
      [hidden addObject:p.name];
  _grid.hiddenNames = hidden;
  _grid.layout = report ? [report placedParameterLayout] : [RDLParameterLayout defaultLayout];
  [self showSelection];
}

- (void)showSelection {
  RDLSelection *selection = _context.selection;
  if (selection.scope != RDLSelectionScopeParameter)
    return;
  RDLParameterCell *cell = [_grid.layout cellOfParameterNamed:selection.parameter.name];
  if (cell)
    [_grid selectColumn:cell.column row:cell.row];
}

#pragma mark - The grid's

- (void)parameterGridDidChangeSelection:(RDLParameterGridView *)grid {
  RDLParameter *p = [_context.report parameterNamed:[grid selectedParameterName]];
  if (p)
    [_context.selection selectParameter:p];
}

- (void)parameterGrid:(RDLParameterGridView *)grid
    moveParameterNamed:(NSString *)name
              toColumn:(NSUInteger)column
                   row:(NSUInteger)row {
  RDL_UNUSED(grid);
  RDLParameterLayout *layout = [_context.report placedParameterLayout];
  if ([layout moveParameterNamed:name toColumn:column row:row])
    [_context.editor setParameterLayout:layout];
}

- (void)parameterGridDidDoubleClick:(RDLParameterGridView *)grid {
  if ([grid selectedParameterName] == nil)
    [self addParameter:nil];
}

#pragma mark - Commands

// The placed layout, changed by `change`; set only when it says it changed something.
- (void)arrange:(BOOL (^)(RDLParameterLayout *layout, NSUInteger column, NSUInteger row))change {
  NSUInteger column = _grid.selectedColumn, row = _grid.selectedRow;
  if (column == NSNotFound)
    return;
  RDLParameterLayout *layout = [_context.report placedParameterLayout];
  if (change(layout, column, row))
    [_context.editor setParameterLayout:layout];
}

// In the selected cell when it is empty, else the first free one.
- (void)addParameter:(id)sender {
  RDL_UNUSED(sender);
  RDLReport *report = _context.report;
  if (report == nil)
    return;
  RDLParameter *parameter = [report newParameter];
  NSUInteger column = _grid.selectedColumn, row = _grid.selectedRow;
  // The layout first, so the step keeps the adding's name.
  [_context.editor beginGroup:@"Add Parameter"];
  if (column != NSNotFound && [_grid selectedParameterName] == nil) {
    NSArray<NSString *> *names = [[report.parameters valueForKey:@"name"] arrayByAddingObject:parameter.name];
    RDLParameterLayout *layout = [report.parameterLayout layoutPlacingParameterNames:names];
    if ([layout moveParameterNamed:parameter.name toColumn:column row:row])
      [_context.editor setParameterLayout:layout];
  }
  [_context.editor addParameter:parameter];
  [_context.editor endGroup];
  [_context.selection selectParameter:parameter];
}

- (void)deleteParameter:(id)sender {
  RDL_UNUSED(sender);
  RDLParameter *parameter = [_context.report parameterNamed:[_grid selectedParameterName]];
  if (parameter)
    [_context.editor removeParameter:parameter];
}

- (void)editParameter:(id)sender {
  RDL_UNUSED(sender);
  RDLParameter *parameter = [_context.report parameterNamed:[_grid selectedParameterName]];
  if (parameter)
    [_context.selection selectParameter:parameter];
}

- (void)insertColumnLeft:(id)sender {
  RDL_UNUSED(sender);
  [self arrange:^BOOL(RDLParameterLayout *layout, NSUInteger column, NSUInteger row) {
    RDL_UNUSED(row);
    [layout insertColumnAtIndex:column];
    return YES;
  }];
}

- (void)insertColumnRight:(id)sender {
  RDL_UNUSED(sender);
  [self arrange:^BOOL(RDLParameterLayout *layout, NSUInteger column, NSUInteger row) {
    RDL_UNUSED(row);
    [layout insertColumnAtIndex:column + 1];
    return YES;
  }];
}

- (void)insertRowAbove:(id)sender {
  RDL_UNUSED(sender);
  [self arrange:^BOOL(RDLParameterLayout *layout, NSUInteger column, NSUInteger row) {
    RDL_UNUSED(column);
    [layout insertRowAtIndex:row];
    return YES;
  }];
}

- (void)insertRowBelow:(id)sender {
  RDL_UNUSED(sender);
  [self arrange:^BOOL(RDLParameterLayout *layout, NSUInteger column, NSUInteger row) {
    RDL_UNUSED(column);
    [layout insertRowAtIndex:row + 1];
    return YES;
  }];
}

- (void)deleteColumn:(id)sender {
  RDL_UNUSED(sender);
  [self arrange:^BOOL(RDLParameterLayout *layout, NSUInteger column, NSUInteger row) {
    RDL_UNUSED(row);
    return [layout removeColumnAtIndex:column];
  }];
}

- (void)deleteRow:(id)sender {
  RDL_UNUSED(sender);
  [self arrange:^BOOL(RDLParameterLayout *layout, NSUInteger column, NSUInteger row) {
    RDL_UNUSED(column);
    return [layout removeRowAtIndex:row];
  }];
}

- (BOOL)validateMenuItem:(NSMenuItem *)item {
  SEL action = [item action];
  BOOL chosen = _grid.selectedColumn != NSNotFound;
  BOOL holding = [_grid selectedParameterName] != nil;
  RDLParameterLayout *layout = _grid.layout;
  if (sel_isEqual(action, @selector(addParameter:)))
    return _context.report != nil;
  if (sel_isEqual(action, @selector(deleteParameter:)) || sel_isEqual(action, @selector(editParameter:)))
    return holding;
  if (sel_isEqual(action, @selector(deleteColumn:)))
    return chosen && [layout canRemoveColumnAtIndex:_grid.selectedColumn];
  if (sel_isEqual(action, @selector(deleteRow:)))
    return chosen && [layout canRemoveRowAtIndex:_grid.selectedRow];
  return chosen;
}

@end
