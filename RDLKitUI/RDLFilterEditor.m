/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLFilterEditor.h"
#import "RDLKitUIBundle.h"
#import "RDLExpressionCell.h"
#import "RDLExpressionEditor.h"
#import "RDLPane.h"

// A copy, so cancelling costs nothing: the report's filters are replaced only on accept.
@interface RDLFilterRow : NSObject
@property (nonatomic, copy) NSString *expression;
@property (nonatomic, assign) RDLFilterOperator oper;
// As typed: one value, two for Between, a comma-separated list for In.
@property (nonatomic, copy) NSString *values;
@end

@implementation RDLFilterRow
@end

@interface RDLFilterEditor () <NSTableViewDataSource, NSTableViewDelegate>
@property (nonatomic, strong) IBOutlet NSWindow *window;
@property (nonatomic, strong) IBOutlet NSTableView *table;
@property (nonatomic, strong) IBOutlet NSTextField *titleLabel;
@property (nonatomic, strong) IBOutlet NSButton *addButton, *removeButton;
@end

@implementation RDLFilterEditor {
  NSMutableArray<RDLFilterRow *> *_rows;
  NSArray<NSString *> *_fields;
  RDLReport *_report;
}

static NSString * const kRDLFilterExpressionItem = @"Expression…";

// Asked of the parsed tree: case, operators and calls are told apart as text checks can't.
static NSString *RDLReferenceName(NSString *source, RDLExprNodeKind wanted) {
  RDLExpr *expr = [RDLExpr expressionWithSource:source];
  RDLExprNode *root = [expr root];
  if (expr == nil || ![expr parsedCompletely] || root == nil || root.kind != wanted)
    return nil;
  // Fields!X.IsMissing is a question about the field, not the field.
  if ([root.prop length] && [root.prop caseInsensitiveCompare:@"Value"] != NSOrderedSame)
    return nil;
  return [root.name length] ? root.name : nil;
}

+ (NSString *)fieldNameInExpression:(NSString *)source {
  return RDLReferenceName(source, RDLExprNodeKindField);
}

// nil unless it is a plain "=Parameters!X.Value".
+ (NSString *)parameterNameInExpression:(NSString *)source {
  return RDLReferenceName(source, RDLExprNodeKindParameter);
}

// A list filter is written against these, as SSRS does, so the list is chosen at run time.
- (NSArray<NSString *> *)multiValueParameterNames {
  NSMutableArray *names = [NSMutableArray array];
  for (RDLParameter *p in _report.parameters)
    if (p.multiValue && [p.name length])
      [names addObject:p.name];
  return names;
}

- (NSArray<NSString *> *)itemsForRow:(RDLFilterRow *)row {
  NSMutableArray *items = [NSMutableArray arrayWithArray:_fields];
  NSString *field = [[self class] fieldNameInExpression:row.expression];
  // The row's own field must be listed even if the dataset doesn't declare it, or the popup shows the wrong one.
  if (field != nil && ![items containsObject:field])
    [items addObject:field];
  if (field == nil && [row.expression length])
    [items addObject:row.expression];
  [items addObject:kRDLFilterExpressionItem];
  return items;
}

+ (NSArray<NSNumber *> *)operators {
  return @[
    @(RDLFilterOperatorEqual), @(RDLFilterOperatorNotEqual),
    @(RDLFilterOperatorGreaterThan), @(RDLFilterOperatorGreaterThanOrEqual),
    @(RDLFilterOperatorLessThan), @(RDLFilterOperatorLessThanOrEqual),
    @(RDLFilterOperatorLike), @(RDLFilterOperatorContains),
    @(RDLFilterOperatorIn), @(RDLFilterOperatorBetween),
    @(RDLFilterOperatorTopN), @(RDLFilterOperatorBottomN),
    @(RDLFilterOperatorTopPercent), @(RDLFilterOperatorBottomPercent)
  ];
}

// Values are read culture-invariantly: numbers with a dot and no separators, dates ISO.
- (NSString *)valueHintForOperator:(RDLFilterOperator)op {
  switch (op) {
    case RDLFilterOperatorIn:
      return [[self multiValueParameterNames] count]
                 ? @"a multi-value parameter — the list is chosen when the report runs"
                 : @"a multi-value parameter; this report has none yet";
    case RDLFilterOperatorBetween:
      return @"two values, separated by a comma — 100, 500";
    case RDLFilterOperatorTopN:
    case RDLFilterOperatorBottomN:
      return @"how many rows to keep — 10";
    case RDLFilterOperatorTopPercent:
    case RDLFilterOperatorBottomPercent:
      return @"a percentage of the rows — 25";
    case RDLFilterOperatorLike:
      return @"a pattern — Oil%";
    default:
      return @"the value to compare against — 1234.5, or 2026-09-07 for a date";
  }
}

#pragma mark - Between the panel and the model

+ (NSString *)joinedValues:(NSArray<RDLValue *> *)values {
  NSMutableArray *parts = [NSMutableArray array];
  for (RDLValue *v in values)
    [parts addObject:[v source] ?: @""];
  return [parts componentsJoinedByString:@", "];
}

// An expression is taken whole: its commas, as in IIf(x, 1, 2), are its own.
+ (NSArray<RDLValue *> *)valuesFromString:(NSString *)text {
  NSString *trimmed =
      [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
  if ([trimmed length] == 0)
    return @[];
  if ([RDLExpr isExpressionSource:trimmed])
    return @[ [RDLValue valueWithSource:trimmed] ];
  NSMutableArray *out = [NSMutableArray array];
  for (NSString *piece in [trimmed componentsSeparatedByString:@","]) {
    NSString *one =
        [piece stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if ([one length])
      [out addObject:[RDLValue literal:one]];
  }
  return out;
}

- (NSArray<RDLFilter *> *)filters {
  NSMutableArray *out = [NSMutableArray array];
  for (RDLFilterRow *row in _rows) {
    if ([[row.expression stringByTrimmingCharactersInSet:
                             [NSCharacterSet whitespaceCharacterSet]] length] == 0)
      continue;
    RDLFilter *f = [[RDLFilter alloc] init];
    f.expression = [RDLValue valueWithSource:row.expression];
    f.oper = row.oper != RDLFilterOperatorUnspecified ? row.oper : RDLFilterOperatorEqual;
    [f.values addObjectsFromArray:[[self class] valuesFromString:row.values]];
    [out addObject:f];
  }
  return out;
}

#pragma mark - Running

+ (instancetype)editorForFilters:(NSArray<RDLFilter *> *)filters
                           title:(NSString *)title
                          fields:(NSArray<NSString *> *)fields
                          report:(RDLReport *)report {
  RDLFilterEditor *ed = [[RDLFilterEditor alloc] init];
  ed->_report = report;
  ed->_fields = [fields copy] ?: @[];
  ed->_rows = [NSMutableArray array];
  for (RDLFilter *f in filters) {
    RDLFilterRow *row = [[RDLFilterRow alloc] init];
    row.expression = [f.expression source] ?: @"";
    row.oper = f.oper;
    row.values = [self joinedValues:f.values];
    [ed->_rows addObject:row];
  }
  NSNib *nib = [[NSNib alloc] initWithNibNamed:@"RDLFilterEditor"
                                        bundle:RDLKitUIBundle()];
  if (![nib instantiateWithOwner:ed topLevelObjects:NULL])
    return nil;
  RDLOwnWindow(ed.window);
  [ed.window setTitle:[title length] ? [NSString stringWithFormat:@"Filters — %@", title]
                                     : @"Filters"];
  [ed prepareTable];
  [ed.table reloadData];
  [ed showHint];
  return ed;
}

+ (NSArray<RDLFilter *> *)runForFilters:(NSArray<RDLFilter *> *)filters
                                  title:(NSString *)title
                                 fields:(NSArray<NSString *> *)fields
                                 report:(RDLReport *)report {
  RDLFilterEditor *ed = [self editorForFilters:filters title:title fields:fields report:report];
  if (ed == nil)
    return nil;
  [ed.window center];
  NSInteger code = [NSApp runModalForWindow:ed.window];
  [[ed.table window] makeFirstResponder:nil];
  NSArray *edited = [ed filters];
  [ed.window orderOut:nil];
  return code == NSModalResponseOK ? edited : nil;
}

- (void)prepareTable {
  NSPopUpButtonCell *fieldPop = [[NSPopUpButtonCell alloc] initTextCell:@"" pullsDown:NO];
  [fieldPop setBordered:NO];
  [[_table tableColumnWithIdentifier:@"expression"] setDataCell:fieldPop];

  NSPopUpButtonCell *pop = [[NSPopUpButtonCell alloc] initTextCell:@"" pullsDown:NO];
  [pop setBordered:NO];
  for (NSNumber *op in [[self class] operators])
    [pop addItemWithTitle:RDLStringFromFilterOperator((RDLFilterOperator)[op integerValue])];
  [[_table tableColumnWithIdentifier:@"operator"] setDataCell:pop];

  NSTableColumn *values = [_table tableColumnWithIdentifier:@"values"];
  RDLExpressionCell *valueCell = [[RDLExpressionCell alloc] init];
  [valueCell setEditable:YES];
  [valueCell setFont:[[values dataCell] font] ?: [NSFont systemFontOfSize:11]];
  valueCell.buttonTarget = self;
  valueCell.buttonAction = @selector(editValueExpression:);
  [values setDataCell:valueCell];
}

// For In, a combo box: a popup couldn't take an expression, and a modal editor inside a cell edit misbehaves.
- (id)tableView:(NSTableView *)tableView
    dataCellForTableColumn:(NSTableColumn *)column
                       row:(NSInteger)row {
  (void)tableView;
  if (column == nil || row < 0 || row >= (NSInteger)[_rows count])
    return nil;
  if (![[column identifier] isEqualToString:@"values"])
    return nil;
  if (_rows[(NSUInteger)row].oper != RDLFilterOperatorIn)
    return nil;
  NSComboBoxCell *combo = [[NSComboBoxCell alloc] initTextCell:@""];
  [combo setEditable:YES];
  [combo setBordered:NO];
  [combo setCompletes:YES];
  // The whole expression is stored, so nothing later guesses whether a name meant a parameter.
  for (NSString *name in [self multiValueParameterNames])
    [combo addItemWithObjectValue:[NSString stringWithFormat:@"=Parameters!%@.Value", name]];
  return combo;
}

- (void)tableView:(NSTableView *)tableView
    willDisplayCell:(id)cell
     forTableColumn:(NSTableColumn *)column
                row:(NSInteger)row {
  (void)tableView;
  if (![[column identifier] isEqualToString:@"expression"] ||
      ![cell isKindOfClass:[NSPopUpButtonCell class]] || row < 0 ||
      row >= (NSInteger)[_rows count])
    return;
  NSPopUpButtonCell *pop = cell;
  [pop removeAllItems];
  [pop addItemsWithTitles:[self itemsForRow:_rows[(NSUInteger)row]]];
}

// The cell edit ends first: a modal panel over an editing table leaves the field editor behind it and hangs.
- (void)editValueExpression:(id)sender {
  (void)sender;
  NSInteger row = [_table clickedRow];
  if (row < 0 || row >= (NSInteger)[_rows count])
    return;
  [[_table window] makeFirstResponder:_table];
  RDLFilterRow *r = _rows[(NSUInteger)row];
  NSString *edited = [RDLExpressionEditor runForSource:r.values ?: @""
                                               context:RDLExpressionContextText
                                                report:_report];
  if (edited == nil)
    return;
  r.values = edited;
  [_table reloadData];
}

- (void)showHint {
  NSInteger row = [_table selectedRow];
  RDLFilterOperator op = (row >= 0 && row < (NSInteger)[_rows count])
                             ? _rows[(NSUInteger)row].oper
                             : RDLFilterOperatorEqual;
  [_titleLabel setStringValue:[NSString stringWithFormat:@"Value: %@.",
                                                         [self valueHintForOperator:op]]];
}

#pragma mark - Actions

- (void)addFilter:(id)sender {
  (void)sender;
  RDLFilterRow *row = [[RDLFilterRow alloc] init];
  row.expression = @"";
  row.oper = RDLFilterOperatorEqual;
  row.values = @"";
  [_rows addObject:row];
  [_table reloadData];
  NSUInteger last = [_rows count] - 1;
  [_table selectRowIndexes:[NSIndexSet indexSetWithIndex:last] byExtendingSelection:NO];
  [self showHint];
}

- (void)removeFilter:(id)sender {
  (void)sender;
  NSInteger row = [_table selectedRow];
  if (row < 0 || row >= (NSInteger)[_rows count])
    return;
  [_rows removeObjectAtIndex:(NSUInteger)row];
  [_table reloadData];
  [self showHint];
}

- (void)editExpression:(id)sender {
  (void)sender;
  NSInteger row = [_table selectedRow];
  if (row < 0 || row >= (NSInteger)[_rows count])
    return;
  RDLFilterRow *filterRow = _rows[(NSUInteger)row];
  NSString *edited = [RDLExpressionEditor runForSource:filterRow.expression
                                               context:RDLExpressionContextText
                                                report:_report];
  if (edited == nil)
    return;
  filterRow.expression = edited;
  [_table reloadData];
}

- (void)accept:(id)sender {
  (void)sender;
  [NSApp stopModalWithCode:NSModalResponseOK];
}

- (void)cancel:(id)sender {
  (void)sender;
  [NSApp stopModalWithCode:NSModalResponseCancel];
}

#pragma mark - Table

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
  (void)tableView;
  return (NSInteger)[_rows count];
}

- (id)tableView:(NSTableView *)tableView
    objectValueForTableColumn:(NSTableColumn *)column
                          row:(NSInteger)row {
  (void)tableView;
  if (row < 0 || row >= (NSInteger)[_rows count])
    return @"";
  RDLFilterRow *r = _rows[(NSUInteger)row];
  NSString *identifier = [column identifier];
  if ([identifier isEqualToString:@"expression"]) {
    NSArray<NSString *> *items = [self itemsForRow:r];
    NSString *field = [[self class] fieldNameInExpression:r.expression];
    NSUInteger at = [items indexOfObject:field ?: (r.expression ?: @"")];
    return @(at == NSNotFound ? 0 : (NSInteger)at);
  }
  if ([identifier isEqualToString:@"operator"])
    return @([[[self class] operators] indexOfObject:@(r.oper)] == NSNotFound
                 ? 0
                 : (NSInteger)[[[self class] operators] indexOfObject:@(r.oper)]);
  return r.values ?: @"";
}

- (void)tableView:(NSTableView *)tableView
    setObjectValue:(id)value
    forTableColumn:(NSTableColumn *)column
               row:(NSInteger)row {
  (void)tableView;
  if (row < 0 || row >= (NSInteger)[_rows count])
    return;
  RDLFilterRow *r = _rows[(NSUInteger)row];
  NSString *identifier = [column identifier];
  if ([identifier isEqualToString:@"expression"]) {
    NSArray<NSString *> *items = [self itemsForRow:r];
    NSInteger index = [value integerValue];
    NSString *chosen = (index >= 0 && index < (NSInteger)[items count])
                           ? items[(NSUInteger)index]
                           : nil;
    if ([chosen isEqualToString:kRDLFilterExpressionItem]) {
      [_table selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row]
          byExtendingSelection:NO];
      [self editExpression:nil];
    } else if ([_fields containsObject:chosen]) {
      r.expression = [RDLValue sourceReadingField:chosen];
    } else if (chosen != nil) {
      r.expression = chosen;
    }
  } else if ([identifier isEqualToString:@"operator"]) {
    NSInteger index = [value integerValue];
    NSArray *ops = [[self class] operators];
    if (index >= 0 && index < (NSInteger)[ops count])
      r.oper = (RDLFilterOperator)[ops[(NSUInteger)index] integerValue];
    [self showHint];
  } else {
    r.values = [value description];
  }
}

- (void)tableViewSelectionDidChange:(NSNotification *)note {
  (void)note;
  [self showHint];
}

@end
