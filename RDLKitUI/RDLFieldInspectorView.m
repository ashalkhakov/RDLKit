/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLFieldInspectorView.h"
#import "RDLEditingContext.h"
#import "RDLEditor.h"
#import "RDLExpressionField.h"
#import "RDLExpressionEditor.h"
#import "RDLKit.h"
#import "RDLDatasetFieldsView.h"
#import "RDLPane.h"
#import "RDLToolbarIcons.h"

@interface RDLFieldInspectorView () <NSTextFieldDelegate>
@property (nonatomic, strong) IBOutlet NSView *content;
@property (nonatomic, strong) IBOutlet NSTextField *nameField;
@property (nonatomic, strong) IBOutlet NSTextField *dataFieldField;
@property (nonatomic, strong) IBOutlet NSTextField *dataFieldLabel;
// RDL gives a Field a DataField or a Value, never both, so this is a choice.
@property (nonatomic, strong) IBOutlet NSPopUpButton *kindPop;
@property (nonatomic, strong) IBOutlet NSTextField *kindLabel;
@property (nonatomic, strong) IBOutlet NSTextField *kindHint;
@property (nonatomic, strong) IBOutlet NSTextField *valueLabel;
@property (nonatomic, strong) IBOutlet NSPopUpButton *typePop;
@property (nonatomic, strong) IBOutlet RDLExpressionField *valueField;
@property (nonatomic, strong) IBOutlet NSButton *valueExprButton;
@property (nonatomic, strong) IBOutlet NSTextField *empty;
@end

@implementation RDLFieldInspectorView {
  RDLEditingContext *_context;
  RDLDataSet *_dataSet;
  BOOL _filling;
}

- (instancetype)initWithFrame:(NSRect)frame context:(RDLEditingContext *)context {
  self = [super initWithFrame:frame];
  if (self == nil)
    return nil;
  _context = context;
  if (!RDLLoadPaneNib(self, @"RDLFieldInspectorView"))
    return nil;
  RDLFillHost(self, _content);
  // Filled from the enumeration, which the XIB can't know.
  for (RDLFieldDataType t = RDLFieldDataTypeBoolean; t <= RDLFieldDataTypeString; t++)
    [_typePop addItemWithTitle:RDLStringFromFieldDataType(t)];
  for (NSInteger calculated = 0; calculated <= 1; calculated++)
    [_kindPop addItemWithTitle:
        [NSString stringWithFormat:@"%@ field",
                                   [RDLDatasetFieldsView nameOfKindCalculated:calculated == 1]]];
  _valueField.expressionContext = RDLExpressionContextText;
  RDLSetToolbarIcon(_valueExprButton, RDLToolbarGlyphExpression);
  [self showField:nil ofDataSet:nil];
  return self;
}

- (void)showField:(RDLField *)field ofDataSet:(RDLDataSet *)dataSet {
  _field = field;
  _dataSet = dataSet;
  _filling = YES;
  BOOL any = field != nil;
  for (NSView *v in @[ _nameField, _kindPop, _kindLabel, _kindHint, _typePop ])
    [v setHidden:!any];
  [_empty setHidden:any];
  if (any) {
    [_nameField setStringValue:field.name ?: @""];
    [_dataFieldField setStringValue:field.dataField ?: @""];
    // A field naming no column reads the one named after it.
    [[_dataFieldField cell] setPlaceholderString:field.name ?: @""];
    NSString *type = RDLStringFromFieldDataType(field.dataType) ?: @"String";
    if ([_typePop itemWithTitle:type])
      [_typePop selectItemWithTitle:type];
    [_valueField setStringValue:[field.value source] ?: @""];
    [_kindPop selectItemAtIndex:[field isCalculated] ? 1 : 0];
  }
  [self syncKind];
  _filling = NO;
}

- (void)syncKind {
  BOOL any = _field != nil;
  BOOL calculated = any && [_kindPop indexOfSelectedItem] == 1;
  for (NSView *v in @[ _dataFieldField, _dataFieldLabel ])
    [v setHidden:!any || calculated];
  for (NSView *v in @[ _valueField, _valueLabel, _valueExprButton ])
    [v setHidden:!any || !calculated];
  [_kindHint setStringValue:calculated ? @"An expression the report works out for every row."
                                       : [self columnHint]];
}

// In XML a column is an XPath from the row's own element.
- (NSString *)columnHint {
  if (RDLDataProviderKindFromString(_dataSet.dataSource.dataProvider) == RDLDataProviderKindXML)
    return @"A column of the query: a child or attribute of the row's element, "
           @"or an XPath from it — @No, Customer/Name.";
  return @"A column of the query, read as it comes.";
}

// A new calculated field starts as Nothing: an empty Value would be written back as a query field.
- (void)kindChanged:(id)sender {
  (void)sender;
  if (_filling || _field == nil || _dataSet == nil)
    return;
  BOOL calculated = [_kindPop indexOfSelectedItem] == 1;
  if (calculated == [_field isCalculated]) {
    [self syncKind];
    return;
  }
  if (calculated) {
    NSString *written = [_valueField stringValue];
    _field.value = [RDLValue valueWithSource:[written length] ? written : @"=Nothing"];
    _field.dataField = nil;
  } else {
    _field.value = nil;
    if ([_field.dataField length] == 0)
      _field.dataField = _field.name;
  }
  [self syncKind];
  _filling = YES;
  [_dataFieldField setStringValue:_field.dataField ?: @""];
  [_valueField setStringValue:[_field.value source] ?: @""];
  _filling = NO;
  [_context.editor setFields:[[_dataSet fields] mutableCopy] ofDataSet:_dataSet];
}

// The whole field list: the unit the editor writes and undo restores.
- (void)changed:(id)sender {
  (void)sender;
  if (_filling || _field == nil || _dataSet == nil)
    return;
  NSMutableArray *fields = [[_dataSet fields] mutableCopy];
  NSUInteger index = [fields indexOfObject:_field];
  if (index == NSNotFound)
    return;
  // A copy, so the report's field stays intact for undo until the editor is told.
  RDLField *edited = [_field copy];
  fields[index] = edited;
  NSString *name = [[_nameField stringValue]
      stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
  if ([name length])
    edited.name = name;
  RDLFieldDataType type = RDLFieldDataTypeFromString([_typePop titleOfSelectedItem]);
  if (type != RDLFieldDataTypeUnknown)
    edited.dataType = type;
  // Only the visible kind's box is written, or a stale hidden value would change the field.
  if ([_kindPop indexOfSelectedItem] == 1) {
    NSString *value = [_valueField stringValue];
    edited.value = [RDLValue valueWithSource:[value length] ? value : @"=Nothing"];
    edited.dataField = nil;
  } else {
    NSString *dataField = [_dataFieldField stringValue];
    edited.dataField = [dataField length] ? dataField : edited.name;
    edited.value = nil;
  }
  [_context.editor setFields:fields ofDataSet:_dataSet];
  _field = edited;
}

- (void)controlTextDidEndEditing:(NSNotification *)note {
  [self changed:[note object]];
}

- (void)editValueExpression:(id)sender {
  (void)sender;
  NSString *edited = [RDLExpressionEditor runForSource:[_valueField stringValue]
                                               context:RDLExpressionContextText
                                                report:_context.report];
  if (edited == nil)
    return;
  [_valueField setStringValue:edited];
  [self changed:_valueField];
}

@end
