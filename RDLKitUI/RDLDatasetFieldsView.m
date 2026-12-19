/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLDatasetFieldsView.h"
#import "RDLEditingContext.h"
#import "RDLEditor.h"
#import "RDLKit.h"
#import "RDLPane.h"
#import "RDLFilterEditor.h"
#import "RDLDatasetOptionsEditor.h"
#import "RDLDocument.h"
#import "RDLToolbarIcons.h"

@interface RDLDatasetFieldsView () <NSTableViewDataSource, NSTableViewDelegate>
@property (nonatomic, strong) IBOutlet NSView *content;
@property (nonatomic, strong) IBOutlet NSTableView *table;
@property (nonatomic, strong) IBOutlet NSButton *addButton;
@property (nonatomic, strong) IBOutlet NSButton *addCalculatedButton;
@property (nonatomic, strong) IBOutlet NSButton *filtersButton;
@property (nonatomic, strong) IBOutlet NSButton *optionsButton;
@property (nonatomic, strong) IBOutlet NSButton *removeButton;
@property (nonatomic, strong) IBOutlet NSPopUpButton *sourcePop;
@property (nonatomic, strong) IBOutlet NSTextField *queryField;
@property (nonatomic, strong) IBOutlet NSButton *loadButton;
@property (nonatomic, strong) IBOutlet NSTextField *statusLabel;
@property (nonatomic, strong) IBOutlet NSTextField *title;
@end

@implementation RDLDatasetFieldsView {
  RDLEditingContext *_context;
}

- (instancetype)initWithFrame:(NSRect)frame context:(RDLEditingContext *)context {
  self = [super initWithFrame:frame];
  if (self == nil)
    return nil;
  _context = context;
  if (!RDLLoadPaneNib(self, @"RDLDatasetFieldsView"))
    return nil;
  RDLFillHost(self, _content);
  RDLSetToolbarIcon(_addButton, RDLToolbarGlyphAdd);
  RDLSetToolbarIcon(_addCalculatedButton, RDLToolbarGlyphAddCalculated);
  RDLSetToolbarIcon(_removeButton, RDLToolbarGlyphRemove);
  return self;
}

- (void)setDataSet:(RDLDataSet *)dataSet {
  _dataSet = dataSet;
  [self reload];
}

- (RDLDataSource *)dataSource {
  [_context.report resolveDataSources];
  return _dataSet.dataSource;
}

- (void)reload {
  [_title setStringValue:_dataSet.name ?: @""];
  RDLDataSource *source = [self dataSource];
  [_sourcePop removeAllItems];
  for (RDLDataSource *candidate in _context.report.dataSources)
    [_sourcePop addItemWithTitle:candidate.name ?: @""];
  if (source != nil && [_sourcePop itemWithTitle:source.name])
    [_sourcePop selectItemWithTitle:source.name];
  else if ([_sourcePop numberOfItems])
    [_sourcePop selectItemAtIndex:0];
  [_queryField setStringValue:_dataSet.commandText ?: @""];
  [_sourcePop setEnabled:_dataSet != nil && [_sourcePop numberOfItems] > 0];
  for (NSControl *c in @[ _queryField, _loadButton ])
    [c setEnabled:_dataSet != nil && source != nil];
  [_statusLabel setStringValue:
      _dataSet == nil ? @""
                      : [NSString stringWithFormat:@"%lu row%@",
                                                   (unsigned long)[_dataSet.rows count],
                                                   [_dataSet.rows count] == 1 ? @"" : @"s"]];
  NSUInteger filters = [_dataSet.filters count];
  [_filtersButton setTitle:filters ? [NSString stringWithFormat:@"Filters (%lu)…",
                                                                (unsigned long)filters]
                                   : @"Filters…"];
  [_filtersButton setEnabled:_dataSet != nil];
  [_addButton setEnabled:_dataSet != nil];
  [_addCalculatedButton setEnabled:_dataSet != nil];
  [_title setEnabled:_dataSet != nil];
  [_table reloadData];
}

// Report Builder's words, shared with the inspector.
+ (NSString *)nameOfKindCalculated:(BOOL)calculated {
  return calculated ? @"Calculated" : @"Query";
}

+ (NSString *)sourceOfField:(RDLField *)field {
  if ([field isCalculated])
    return [field.value source] ?: @"";
  return [field.dataField length] ? field.dataField : (field.name ?: @"");
}

- (RDLField *)selectedField {
  NSInteger row = [_table selectedRow];
  NSArray<RDLField *> *fields = [_dataSet fields];
  return (row >= 0 && row < (NSInteger)[fields count]) ? fields[(NSUInteger)row] : nil;
}

- (void)renameDataSet:(id)sender {
  (void)sender;
  NSString *name = [[_title stringValue] stringByTrimmingCharactersInSet:
                                             [NSCharacterSet whitespaceCharacterSet]];
  if (_dataSet == nil || [name length] == 0 || [name isEqualToString:_dataSet.name]) {
    [self reload];
    return;
  }
  [_context.editor renameDataSet:_dataSet to:name];
  [self reload];
}

- (void)sourceChanged:(id)sender {
  (void)sender;
  if (_dataSet == nil)
    return;
  [_context.editor setDataSourceName:[_sourcePop titleOfSelectedItem] ofDataSet:_dataSet];
  [_context.editor setQuery:[_queryField stringValue] ofDataSet:_dataSet];
  [self reload];
}

// Errors are shown: "no rows" and "file not found" otherwise look the same.
- (void)loadData:(id)sender {
  (void)sender;
  if (_dataSet == nil)
    return;
  NSURL *base = [_context.document.fileURL URLByDeletingLastPathComponent];
  RDLDataBinder *binder = [[RDLDataBinder alloc] initWithBaseURL:base];
  NSError *err = nil;
  NSArray *before = _dataSet.fields;
  if (![binder bindDataSet:_dataSet inReport:_context.report error:&err]) {
    [_statusLabel setStringValue:[err localizedDescription] ?: @"could not read the document"];
    return;
  }
  // -bindDataSet: wrote the rows onto the model directly; pass them through the editor so panes reload.
  NSArray *rows = _dataSet.rows;
  NSArray *fields = _dataSet.fields;
  _dataSet.rows = nil;
  _dataSet.fields = before;
  [_context.editor setRows:rows fields:fields ofDataSet:_dataSet];
  [self reload];
}

- (void)editFilters:(id)sender {
  (void)sender;
  if (_dataSet == nil)
    return;
  NSArray<RDLFilter *> *edited = [RDLFilterEditor runForFilters:_dataSet.filters
                                                          title:_dataSet.name
                                                         fields:[_dataSet fieldNames]
                                                         report:_context.report];
  if (edited == nil)
    return;
  [_context.editor setFilters:edited ofDataSet:_dataSet];
  [self reload];
}

- (void)editOptions:(id)sender {
  (void)sender;
  if (_dataSet != nil && [RDLDatasetOptionsEditor runForDataSet:_dataSet context:_context])
    [self reload];
}

- (void)tableViewSelectionDidChange:(NSNotification *)note {
  (void)note;
  [_delegate datasetFieldsView:self didSelectField:[self selectedField]];
}

#pragma mark - Editing

- (void)addField:(id)sender {
  (void)sender;
  if (_dataSet == nil)
    return;
  NSMutableArray *fields = [[_dataSet fields] mutableCopy] ?: [NSMutableArray array];
  RDLField *field = [_dataSet newField];
  [fields addObject:field];
  [_context.editor setFields:fields ofDataSet:_dataSet];
  [self reload];
  [self selectField:field];
}

// Starts as Nothing: with an empty expression the writer would turn it back into a query field.
- (void)addCalculatedField:(id)sender {
  (void)sender;
  if (_dataSet == nil)
    return;
  NSMutableArray *fields = [[_dataSet fields] mutableCopy] ?: [NSMutableArray array];
  RDLField *field = [_dataSet newCalculatedField];
  [fields addObject:field];
  [_context.editor setFields:fields ofDataSet:_dataSet];
  [self reload];
  [self selectField:field];
}

- (void)selectField:(RDLField *)field {
  NSUInteger index = [[_dataSet fields] indexOfObject:field];
  if (index == NSNotFound)
    return;
  [_table selectRowIndexes:[NSIndexSet indexSetWithIndex:index] byExtendingSelection:NO];
  [_delegate datasetFieldsView:self didSelectField:field];
}

- (void)removeField:(id)sender {
  (void)sender;
  NSInteger row = [_table selectedRow];
  if (_dataSet == nil || row < 0 || row >= (NSInteger)[[_dataSet fields] count])
    return;
  NSMutableArray *fields = [[_dataSet fields] mutableCopy];
  [fields removeObjectAtIndex:(NSUInteger)row];
  [_context.editor setFields:fields ofDataSet:_dataSet];
  [self reload];
}

#pragma mark - Table

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
  (void)tableView;
  return (NSInteger)[[_dataSet fields] count];
}

- (id)tableView:(NSTableView *)tableView
    objectValueForTableColumn:(NSTableColumn *)column
                          row:(NSInteger)row {
  (void)tableView;
  NSArray<RDLField *> *fields = [_dataSet fields];
  if (row < 0 || row >= (NSInteger)[fields count])
    return @"";
  RDLField *f = fields[(NSUInteger)row];
  NSString *ident = [column identifier];
  if ([ident isEqualToString:@"type"])
    return RDLStringFromFieldDataType(f.dataType) ?: @"String";
  if ([ident isEqualToString:@"kind"])
    return [[self class] nameOfKindCalculated:[f isCalculated]];
  if ([ident isEqualToString:@"source"])
    return [[self class] sourceOfField:f];
  return f.name ?: @"";
}

- (void)tableView:(NSTableView *)tableView
    setObjectValue:(id)value
    forTableColumn:(NSTableColumn *)column
               row:(NSInteger)row {
  (void)tableView;
  NSArray<RDLField *> *fields = [_dataSet fields];
  if (row < 0 || row >= (NSInteger)[fields count])
    return;
  NSMutableArray *edited = [fields mutableCopy];
  // A copy, so the original stays as the editor's undo state.
  RDLField *f = [edited[(NSUInteger)row] copy];
  edited[(NSUInteger)row] = f;
  NSString *text = [value description];
  if ([[column identifier] isEqualToString:@"type"]) {
    RDLFieldDataType type = RDLFieldDataTypeFromString(text);
    // An unknown type is left alone rather than becoming the enum's first.
    if (type == RDLFieldDataTypeUnknown)
      return;
    f.dataType = type;
  } else {
    if ([text length] == 0)
      return;
    f.name = text;
    // A calculated field gets no DataField, or it would be written back as a plain one.
    if (![f isCalculated] && [f.dataField length] == 0)
      f.dataField = text;
  }
  [_context.editor setFields:edited ofDataSet:_dataSet];
  [self reload];
}

@end
