/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLExpressionEditor.h"
#import "RDLKitUIBundle.h"
#import "RDLExpressionField.h"
#import "RDLExpressionHelper.h"
#import "RDLExpressionTextStorage.h"
#import "RDLPane.h"

@interface RDLExpressionEditor () <NSTableViewDataSource, NSTableViewDelegate, NSTextViewDelegate>
@property (nonatomic, strong) IBOutlet NSWindow *window;
@property (nonatomic, strong) IBOutlet NSTextView *sourceView;
- (void)showStatus;
@property (nonatomic, strong) IBOutlet NSTableView *categoryTable;
@property (nonatomic, strong) IBOutlet NSTableView *itemTable;
@property (nonatomic, strong) IBOutlet NSTextField *summaryLabel;
@property (nonatomic, strong) IBOutlet NSTextField *statusLabel;
@property (nonatomic, strong) IBOutlet NSButton *cancelButton;
@end

@implementation RDLExpressionEditor {
  RDLReport *_report;
  RDLExpressionContext _context;
  NSString *_dataSetName;
  NSArray<RDLFunctionCategory *> *_categories;
  NSArray<RDLFunctionInfo *> *_items;
}

#pragma mark - What there is to pick

// The catalogue's categories, plus three the report itself provides. Those
// depend on the datasets and parameters it has, so they are built here rather
// than listed anywhere -- but they are categories of the same kind, holding
// entries of the same kind, and that is what lets the two tables below be as
// plain as they are.
- (void)buildCategories {
  NSMutableArray *categories = [NSMutableArray array];
  [categories addObject:[RDLFunctionCategory categoryNamed:@"Fields"
                                                containing:[self fieldEntries]]];
  [categories addObject:[RDLFunctionCategory categoryNamed:@"Parameters"
                                                containing:[self parameterEntries]]];
  [categories addObject:[RDLFunctionCategory categoryNamed:@"Globals"
                                                containing:[self globalEntries]]];
  // What else the report gives an expression to read, where it has any.
  RDLExpressionScope *scope = [RDLExpressionScope scopeWithReport:_report dataSetName:_dataSetName];
  NSArray<RDLFunctionInfo *> *items = [self entriesFor:scope.reportItemNames
                                                format:@"ReportItems!%@.Value"
                                               summary:@"What the %@ text box shows."];
  NSArray<RDLFunctionInfo *> *variables = [self entriesFor:scope.variableNames
                                                    format:@"Variables!%@.Value"
                                                   summary:@"The %@ variable."];
  NSMutableArray<RDLFunctionInfo *> *code = [NSMutableArray array];
  for (NSString *name in scope.codeFunctionNames) {
    RDLFunctionInfo *f = RDLEntry([NSString stringWithFormat:@"Code.%@", name],
                                  [NSString stringWithFormat:@"The report's own %@ function.", name]);
    f.insertion = [NSString stringWithFormat:@"Code.%@(", name];
    [code addObject:f];
  }
  if ([items count])
    [categories addObject:[RDLFunctionCategory categoryNamed:@"Report Items" containing:items]];
  if ([variables count])
    [categories addObject:[RDLFunctionCategory categoryNamed:@"Variables" containing:variables]];
  if ([code count])
    [categories addObject:[RDLFunctionCategory categoryNamed:@"Code" containing:code]];
  NSArray<RDLFunctionInfo *> *text = [self localizedTextEntries];
  if ([text count])
    [categories addObject:[RDLFunctionCategory categoryNamed:@"Localized Text" containing:text]];
  [categories addObjectsFromArray:[RDLExpressionCatalog categories]];
  _categories = [categories copy];
}

// A name that stands on its own: it goes in whole, so it is its own insertion,
// and it is its own signature too -- there is nothing to say about its
// arguments because it takes none.
static RDLFunctionInfo *RDLEntry(NSString *name, NSString *summary) {
  RDLFunctionInfo *f = [[RDLFunctionInfo alloc] init];
  f.name = name;
  f.signature = name;
  f.summary = summary;
  return f;
}

- (NSArray<RDLFunctionInfo *> *)entriesFor:(NSArray<NSString *> *)names
                                    format:(NSString *)format
                                   summary:(NSString *)summary {
  NSMutableArray<RDLFunctionInfo *> *out = [NSMutableArray array];
  for (NSString *name in names)
    [out addObject:RDLEntry([NSString stringWithFormat:format, name], [NSString stringWithFormat:summary, name])];
  return out;
}

- (NSArray<RDLFunctionInfo *> *)fieldEntries {
  NSMutableArray *out = [NSMutableArray array];
  for (RDLDataSet *ds in _report.dataSets)
    for (RDLField *f in ds.fields)
      if ([f.name length])
        // The summary is where the two kinds of field are told apart here: an
        // author choosing one should know whether it comes from the data or is
        // worked out, and a calculated field says what it is worked out from.
        [out addObject:RDLEntry([RDLValue referenceToField:f.name],
                                [f isCalculated]
                                    ? [NSString stringWithFormat:@"The %@ calculated field of %@: %@",
                                                                 f.name, ds.name ?: @"the dataset",
                                                                 [f.value source] ?: @""]
                                    : [NSString stringWithFormat:@"The %@ field of %@.", f.name,
                                                                 ds.name ?: @"the dataset"])];
  return out;
}

- (NSArray<RDLFunctionInfo *> *)parameterEntries {
  NSMutableArray *out = [NSMutableArray array];
  for (RDLParameter *p in _report.parameters)
    if ([p.name length])
      [out addObject:RDLEntry([NSString stringWithFormat:@"Parameters!%@.Value", p.name],
                              [NSString stringWithFormat:@"The %@ parameter.", p.name])];
  return out;
}

// The report's localized text: a key of its Strings dataset, looked up for
// the reader -- shown with its text as the data last read gives it, in the
// language the preview is for.
- (NSArray<RDLFunctionInfo *> *)localizedTextEntries {
  RDLDataSet *strings = [_report dataSetNamed:RDLStringTableDataSetName];
  NSMutableArray<RDLFunctionInfo *> *out = [NSMutableArray array];
  for (id row in strings.rows) {
    NSString *key = [row isKindOfClass:[NSDictionary class]] ? row[RDLStringTableKeyField] : nil;
    if (![key isKindOfClass:[NSString class]] || [key length] == 0)
      continue;
    NSString *text = row[RDLStringTableValueField];
    NSString *literal = [key stringByReplacingOccurrencesOfString:@"\"" withString:@"\"\""];
    // Listed by its key, with its text; what goes in is the lookup.
    RDLFunctionInfo *f = RDLEntry(key, [text isKindOfClass:[NSString class]] ? text : @"");
    f.insertion = [NSString stringWithFormat:@"Lookup(\"%@\", %@, %@, \"%@\")", literal,
                                             [RDLValue referenceToField:RDLStringTableKeyField],
                                             [RDLValue referenceToField:RDLStringTableValueField], RDLStringTableDataSetName];
    f.signature = f.insertion;
    [out addObject:f];
  }
  return out;
}

- (NSArray<RDLFunctionInfo *> *)globalEntries {
  return @[
    RDLEntry(@"Globals!PageNumber", @"The page being printed."),
    RDLEntry(@"Globals!TotalPages", @"How many pages there are."),
    RDLEntry(@"Globals!ReportName", @"The report's name."),
    RDLEntry(@"Globals!ExecutionTime", @"When the report was run."),
    RDLEntry(@"Globals!OverallPageNumber", @"The page, counted across page-number resets."),
    RDLEntry(@"Globals!OverallTotalPages", @"How many pages there are, across resets."),
    RDLEntry(@"Globals!PageName", @"The name of the page being printed."),
    RDLEntry(@"Globals!RenderFormat.Name", @"What the report is being rendered as: PDF, HTML5, or RPL in the preview."),
    RDLEntry(@"Globals!RenderFormat.IsInteractive", @"True when the report is read on screen."),
    RDLEntry(@"User!UserID", @"Who is running the report."),
    RDLEntry(@"User!Language", @"The culture of whoever is reading the report."),
  ];
}

- (NSArray<NSString *> *)categoryNames {
  NSMutableArray *names = [NSMutableArray array];
  for (RDLFunctionCategory *c in _categories)
    [names addObject:c.name];
  return names;
}

- (void)selectCategoryNamed:(NSString *)name {
  NSUInteger i = [[self categoryNames] indexOfObject:name];
  if (i == NSNotFound)
    return;
  _items = [_categories[i] functions];
  [_categoryTable selectRowIndexes:[NSIndexSet indexSetWithIndex:i] byExtendingSelection:NO];
  [_itemTable reloadData];
  [self showSummary];
}

#pragma mark - The source

- (NSString *)source {
  return [[self sourceStorage] string];
}

- (NSTextStorage *)sourceStorage {
  return [_sourceView textStorage];
}

// What the expression is, in one line: a literal, an expression that parses, or
// one the parser could not finish. The context is named either way, since that
// is what the result has to be.
- (void)showStatus {
  NSString *text = [self source];
  NSString *expects = RDLExpressionContextDescription(_context);
  if (![RDLExpr isExpressionSource:text]) {
    [_statusLabel setStringValue:[NSString stringWithFormat:
                                               @"A literal. Begin with = to compute it. Expects %@.",
                                               expects]];
    return;
  }
  RDLExpr *expr = [RDLExpr expressionWithSource:text];
  if (expr == nil || !expr.parsedCompletely) {
    [_statusLabel setStringValue:@"The expression ends before the text does; the rest is ignored."];
    return;
  }
  // What the checker finds, the first thing first, and how many more.
  RDLDiagnostic *first = [_diagnostics firstObject];
  if (first == nil) {
    [_statusLabel setStringValue:[NSString stringWithFormat:@"An expression. Expects %@.", expects]];
    return;
  }
  NSString *message = [first.message length] ? first.message : @"something is wrong";
  NSString *sentence = [[[message substringToIndex:1] uppercaseString]
      stringByAppendingString:[message substringFromIndex:1]];
  NSUInteger more = [_diagnostics count] - 1;
  [_statusLabel setStringValue:more ? [NSString stringWithFormat:@"%@ (and %lu more).", sentence, (unsigned long)more]
                                    : [NSString stringWithFormat:@"%@.", sentence]];
  [_statusLabel setToolTip:[[_diagnostics valueForKey:@"message"] componentsJoinedByString:@"\n"]];
}

- (void)check {
  _diagnostics = [RDLChecker checkExpression:[self source] inReport:_report dataSetName:_dataSetName] ?: @[];
  [_statusLabel setToolTip:nil];
  [self showStatus];
}

- (NSString *)status {
  return [_statusLabel stringValue];
}

- (void)showSummary {
  NSInteger row = [_itemTable selectedRow];
  if (row < 0 || row >= (NSInteger)[_items count]) {
    [_summaryLabel setStringValue:@""];
    return;
  }
  RDLFunctionInfo *f = _items[(NSUInteger)row];
  [_summaryLabel setStringValue:[NSString stringWithFormat:@"%@ — %@", f.signature, f.summary]];
}

#pragma mark - Actions

// Inserted at the caret, replacing the selection, which is what makes the
// picker useful mid-expression rather than only at the end.
- (void)insert:(id)sender {
  (void)sender;
  NSInteger row = [_itemTable selectedRow];
  if (row < 0 || row >= (NSInteger)[_items count])
    return;
  NSString *text = [_items[(NSUInteger)row] insertion];
  NSTextStorage *storage = [_sourceView textStorage];
  NSRange at = [_sourceView selectedRange];
  if (at.location == NSNotFound)
    at = NSMakeRange([storage length], 0);
  // An empty field becomes an expression: that is what the editor is for.
  if ([storage length] == 0) {
    [storage replaceCharactersInRange:NSMakeRange(0, 0) withString:@"="];
    at = NSMakeRange(1, 0);
  }
  [storage replaceCharactersInRange:at withString:text];
  [_sourceView setSelectedRange:NSMakeRange(at.location + [text length], 0)];
  [self check];
}

- (void)ok:(id)sender {
  (void)sender;
  [NSApp stopModalWithCode:NSModalResponseOK];
}

- (void)cancel:(id)sender {
  (void)sender;
  [NSApp stopModalWithCode:NSModalResponseCancel];
}

#pragma mark - Tables

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
  return tableView == _categoryTable ? (NSInteger)[_categories count] : (NSInteger)[_items count];
}

- (id)tableView:(NSTableView *)tableView
    objectValueForTableColumn:(NSTableColumn *)column
                          row:(NSInteger)row {
  (void)column;
  if (tableView == _categoryTable)
    return row < (NSInteger)[_categories count] ? [_categories[(NSUInteger)row] name] : @"";
  return row < (NSInteger)[_items count] ? [_items[(NSUInteger)row] name] : @"";
}

- (void)tableViewSelectionDidChange:(NSNotification *)note {
  if ([note object] == _categoryTable) {
    NSInteger row = [_categoryTable selectedRow];
    if (row >= 0 && row < (NSInteger)[_categories count]) {
      _items = [_categories[(NSUInteger)row] functions];
      [_itemTable reloadData];
    }
  }
  [self showSummary];
}

- (void)textDidChange:(NSNotification *)note {
  (void)note;
  [self check];
}

#pragma mark - Running

+ (instancetype)editorForSource:(NSString *)source
                        context:(RDLExpressionContext)context
                         report:(RDLReport *)report {
  return [self editorForSource:source context:context report:report dataSetName:nil];
}

+ (instancetype)editorForSource:(NSString *)source
                        context:(RDLExpressionContext)context
                         report:(RDLReport *)report
                    dataSetName:(NSString *)dataSetName {
  RDLExpressionEditor *ed = [[RDLExpressionEditor alloc] init];
  ed->_report = report;
  ed->_context = context;
  ed->_dataSetName = [dataSetName copy];
  [ed buildCategories];
  NSNib *nib = [[NSNib alloc] initWithNibNamed:@"RDLExpressionEditor"
                                        bundle:RDLKitUIBundle()];
  if (![nib instantiateWithOwner:ed topLevelObjects:NULL])
    return nil;
  RDLOwnWindow(ed.window);
  // In code and not in the XIB: a text view's storage is reached through its
  // layout manager, and Interface Builder has no way to repoint that.
  [RDLExpressionTextStorage installedInTextView:ed.sourceView];
  [[ed.sourceView textStorage] setAttributedString:
                                   [[NSAttributedString alloc] initWithString:source ?: @""]];
  [ed.sourceView setDelegate:ed];
  [ed selectCategoryNamed:[[ed categoryNames] firstObject]];
  [ed check];
  return ed;
}

+ (NSString *)runForSource:(NSString *)source
                   context:(RDLExpressionContext)context
                    report:(RDLReport *)report {
  return [self runForSource:source context:context report:report dataSetName:nil];
}

+ (NSString *)runForSource:(NSString *)source
                   context:(RDLExpressionContext)context
                    report:(RDLReport *)report
               dataSetName:(NSString *)dataSetName {
  RDLExpressionEditor *ed = [self editorForSource:source context:context report:report dataSetName:dataSetName];
  if (ed == nil)
    return nil;
  [ed.window center];
  NSInteger code = [NSApp runModalForWindow:ed.window];
  NSString *edited = [ed source];
  [ed.window orderOut:nil];
  return code == NSModalResponseOK ? edited : nil;
}

@end
