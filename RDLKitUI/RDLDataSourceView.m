/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLDataSourceView.h"
#import "RDLEditingContext.h"
#import "RDLEditor.h"
#import "RDLKit.h"
#import "RDLPane.h"

// Not RDL vocabulary: RDL encodes it as which connect-string key is used.
typedef NS_ENUM(NSInteger, RDLDocumentLocation) {
  RDLDocumentLocationFile = 0,
  RDLDocumentLocationEmbedded,
};

@interface RDLDataSourceView () <NSTextFieldDelegate, NSTextViewDelegate>
@property (nonatomic, strong) IBOutlet NSView *content;
@property (nonatomic, strong) IBOutlet NSTextField *nameField;
@property (nonatomic, strong) IBOutlet NSPopUpButton *typePop, *wherePop, *delimiterPop;
@property (nonatomic, strong) IBOutlet NSTextField *documentLabel, *documentField, *widthsField;
@property (nonatomic, strong) IBOutlet NSButton *headerCheck;
@property (nonatomic, strong) IBOutlet NSScrollView *contentScroll;
@property (nonatomic, strong) IBOutlet NSTextView *contentView;
@property (nonatomic, strong) IBOutlet NSTextField *summaryLabel;
@property (nonatomic, strong) IBOutlet NSTextField *empty;
@end

@implementation RDLDataSourceView {
  BOOL _unknownProvider;
  RDLEditingContext *_context;
  BOOL _filling;
}

// Named: nobody can type a tab into a properties line.
+ (NSArray<NSString *> *)delimiterNames {
  return @[ @"Comma", @"Tab", @"Semicolon", @"Pipe", @"Space" ];
}

- (instancetype)initWithFrame:(NSRect)frame context:(RDLEditingContext *)context {
  self = [super initWithFrame:frame];
  if (self == nil)
    return nil;
  _context = context;
  if (!RDLLoadPaneNib(self, @"RDLDataSourceView"))
    return nil;
  RDLFillHost(self, _content);
  for (RDLDataProviderKind kind = RDLDataProviderKindJSON; kind <= RDLDataProviderKindCSV; kind++)
    [_typePop addItemWithTitle:RDLStringFromDataProviderKind(kind)];
  [_wherePop addItemWithTitle:@"A file beside the report"];
  [_wherePop addItemWithTitle:@"Carried in the report"];
  for (NSString *name in [[self class] delimiterNames])
    [_delimiterPop addItemWithTitle:name];
  [_contentView setFont:[NSFont userFixedPitchFontOfSize:11]];
  [self reload];
  return self;
}

- (void)setDataSource:(RDLDataSource *)dataSource {
  _dataSource = dataSource;
  [self reload];
}

- (RDLDataProviderKind)chosenKind {
  NSInteger index = [_typePop indexOfSelectedItem];
  return index < 0 ? RDLDataProviderKindJSON
                   : (RDLDataProviderKind)(RDLDataProviderKindJSON + index);
}

- (RDLDocumentLocation)chosenLocation {
  return [_wherePop indexOfSelectedItem] == 1 ? RDLDocumentLocationEmbedded
                                              : RDLDocumentLocationFile;
}

#pragma mark - Model -> pane

- (void)reload {
  _filling = YES;
  BOOL any = _dataSource != nil;
  RDLDataProviderKind kind = _dataSource.providerKind;
  // Unknown providers are left as written; treating them as JSON rewrote the provider and connect string on any edit.
  _unknownProvider = any && kind == RDLDataProviderKindUnspecified;
  if (kind == RDLDataProviderKindUnspecified)
    kind = RDLDataProviderKindJSON;

  [_nameField setStringValue:_dataSource.name ?: @""];
  [_typePop selectItemAtIndex:kind - RDLDataProviderKindJSON];

  BOOL embedded = _dataSource.documentSource == RDLDocumentSourceEmbedded;
  [_wherePop selectItemAtIndex:embedded ? 1 : 0];
  [_documentField setStringValue:_dataSource.documentPath ?: @""];
  [_contentView setString:_dataSource.keptData ?: @""];

  NSString *headers = [_dataSource connectionOption:@"hasheaders"] ?: [_dataSource connectionOption:@"headers"];
  [_headerCheck setState:(headers == nil || [headers boolValue]) ? NSOnState : NSOffState];
  NSString *delimiter = [_dataSource connectionOption:@"delimiter"] ?: @"Comma";
  if ([_delimiterPop itemWithTitle:[delimiter capitalizedString]])
    [_delimiterPop selectItemWithTitle:[delimiter capitalizedString]];
  else
    [_delimiterPop selectItemAtIndex:0];
  [_widthsField setStringValue:[_dataSource connectionOption:@"widths"] ?: @""];

  [self syncVisibility];
  _filling = NO;
}

- (void)syncVisibility {
  BOOL any = _dataSource != nil;
  BOOL csv = [self chosenKind] == RDLDataProviderKindCSV;
  BOOL embedded = [self chosenLocation] == RDLDocumentLocationEmbedded;
  for (NSView *v in @[ _nameField, _typePop, _wherePop, _documentLabel ])
    [v setHidden:!any];
  for (NSView *v in @[ _headerCheck, _delimiterPop, _widthsField ])
    [v setHidden:!any || !csv];
  [_documentField setHidden:!any || embedded];
  [_contentScroll setHidden:!any || !embedded];
  [_empty setHidden:any];
  [_documentLabel setStringValue:embedded ? @"Content" : @"File"];
  for (NSView *v in @[ _typePop, _wherePop, _documentField, _headerCheck, _delimiterPop, _widthsField ])
    [(NSControl *)v setEnabled:!_unknownProvider];
  [_contentView setEditable:!_unknownProvider];
  [_summaryLabel setStringValue:any ? (_unknownProvider
                                           ? [NSString stringWithFormat:@"%@ source, shown as the file has it: %@",
                                                                        _dataSource.dataProvider ?: @"Unknown",
                                                                        _dataSource.connectString ?: @""]
                                           : [NSString stringWithFormat:@"Connect string: %@",
                                                                        _dataSource.connectString ?: @""])
                                    : @""];
}

#pragma mark - Pane -> model

// The connect string is one line, so every control writes the whole source.
- (void)changed:(id)sender {
  (void)sender;
  if (_filling || _dataSource == nil || _unknownProvider)
    return;
  RDLDataProviderKind kind = [self chosenKind];
  // Both embedded rows and the document are kept; the connect string says which is read.
  BOOL embedded = [self chosenLocation] == RDLDocumentLocationEmbedded;
  NSMutableDictionary<NSString *, NSString *> *options = [NSMutableDictionary dictionary];
  if (kind == RDLDataProviderKindCSV) {
    // Written both ways: an absent setting means a header row.
    options[@"hasheaders"] = [_headerCheck state] == NSOnState ? @"true" : @"false";
    NSString *delimiter = [_delimiterPop titleOfSelectedItem];
    if ([delimiter length] && ![delimiter isEqualToString:@"Comma"])
      options[@"delimiter"] = delimiter;
    options[@"widths"] = [_widthsField stringValue];
  }
  NSString *said = [_dataSource connectStringAs:kind
                                       document:embedded ? nil : [_documentField stringValue]
                                       keptData:embedded ? ([_contentView string] ?: @"") : nil
                                        reading:embedded ? RDLDocumentSourceEmbedded : RDLDocumentSourceFile
                                        options:options];
  [_context.editor setProvider:RDLStringFromDataProviderKind(kind)
                 connectString:said
                  ofDataSource:_dataSource];
  [self syncVisibility];
}

- (void)rename:(id)sender {
  (void)sender;
  if (_filling || _dataSource == nil)
    return;
  NSString *name = [[_nameField stringValue]
      stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
  if ([name length] == 0 || [name isEqualToString:_dataSource.name]) {
    [self reload];
    return;
  }
  [_context.editor renameDataSource:_dataSource to:name];
  [self reload];
}

- (void)controlTextDidEndEditing:(NSNotification *)note {
  if ([note object] == _nameField)
    [self rename:_nameField];
  else
    [self changed:[note object]];
}

- (void)textDidEndEditing:(NSNotification *)note {
  (void)note;
  [self changed:_contentView];
}

@end
