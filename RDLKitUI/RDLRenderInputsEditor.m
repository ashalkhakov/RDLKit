/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLRenderInputsEditor.h"
#import "RDLKitUIBundle.h"
#import "RDLDocument.h"
#import "RDLEditingContext.h"
#import "RDLEditor.h"
#import "RDLKit.h"
#import "RDLPane.h"
#import "RDLParameterPrompts.h"

static const CGFloat kRowGap = 8;

// Flipped, laying out top-down.
@interface RDLInputsStack : NSView
@end
@implementation RDLInputsStack
- (BOOL)isFlipped {
  return YES;
}
@end

@interface RDLRenderInputsEditor () <NSTextFieldDelegate>
@property (nonatomic, strong) IBOutlet NSWindow *window;
@property (nonatomic, strong) IBOutlet NSScrollView *scroll;
@property (nonatomic, strong) IBOutlet NSTextField *headingLabel;
@property (nonatomic, strong) IBOutlet NSButton *okButton;
@property (nonatomic, strong) IBOutlet NSButton *cancelButton;
@property (nonatomic, strong) IBOutlet RDLInputsStack *stack;
@property (nonatomic, strong) IBOutlet NSTextField *parametersHeading;
@property (nonatomic, strong) IBOutlet NSButton *defaultsButton;
@property (nonatomic, strong) IBOutlet NSTextField *noParametersLabel;
@property (nonatomic, strong) IBOutlet NSTextField *readerHeading;
@property (nonatomic, strong) IBOutlet NSTextField *languageLabel;
@property (nonatomic, strong) IBOutlet NSComboBox *languageBox;
@property (nonatomic, strong) IBOutlet NSTextField *readerWhereLabel;
@property (nonatomic, strong) IBOutlet NSTextField *dataHeading;
@property (nonatomic, strong) IBOutlet NSTextField *dataExplanation;
@property (nonatomic, strong) IBOutlet NSTextField *noDataLabel;
@property (nonatomic, strong) IBOutlet NSTextField *sourceTitlePrototype;
@property (nonatomic, strong) IBOutlet NSPopUpButton *readsPopPrototype;
@property (nonatomic, strong) IBOutlet NSTextField *documentFieldPrototype;
@property (nonatomic, strong) IBOutlet NSButton *chooseButtonPrototype;
@end

@implementation RDLRenderInputsEditor {
  RDLEditingContext *_context;
  // So OK writes only what changed.
  NSArray<RDLDataSource *> *_sources;
  NSMutableArray<NSTextField *> *_documentFields;
  NSMutableArray<NSString *> *_documentsAsFound;
  NSMutableArray<NSPopUpButton *> *_readsPops;
  // Prompts write through to the document for a live preview; Cancel restores these.
  NSDictionary *_paramsAsFound;
  NSDictionary *_multiParamsAsFound;
}

+ (BOOL)runForContext:(RDLEditingContext *)context {
  RDLRenderInputsEditor *editor = [self editorForContext:context];
  if (editor == nil)
    return NO;
  [editor.window center];
  NSInteger code = [NSApp runModalForWindow:editor.window];
  [editor.window orderOut:nil];
  if (code == NSModalResponseOK)
    return [editor apply];
  [editor putValuesBack];
  return NO;
}

+ (instancetype)editorForContext:(RDLEditingContext *)context {
  if (context == nil)
    return nil;
  RDLRenderInputsEditor *editor = [[self alloc] init];
  if (![editor loadForContext:context])
    return nil;
  return editor;
}

- (BOOL)loadForContext:(RDLEditingContext *)context {
  _context = context;
  NSNib *nib = [[NSNib alloc] initWithNibNamed:@"RDLRenderInputsEditor"
                                        bundle:RDLKitUIBundle()];
  if (![nib instantiateWithOwner:self topLevelObjects:NULL])
    return NO;
  RDLOwnWindow(_window);
  RDLDocument *document = _context.document;
  _paramsAsFound = [document.paramValues copy] ?: @{};
  _multiParamsAsFound = [document.multiParamValues copy] ?: @{};
  [self build];
  return YES;
}

#pragma mark - What it asks for

static CGFloat RDLPlaceRow(NSView *view, CGFloat y, CGFloat advance) {
  [view setFrameOrigin:NSMakePoint(NSMinX([view frame]), y)];
  return y + advance;
}

- (id)rowFrom:(NSView *)prototype atY:(CGFloat)y {
  NSView *row = RDLCopyOfPrototype(prototype);
  [row setFrameOrigin:NSMakePoint(NSMinX([prototype frame]), y)];
  [_stack addSubview:row];
  return row;
}

- (void)build {
  RDLReport *report = _context.report;
  _documentFields = [NSMutableArray array];
  _documentsAsFound = [NSMutableArray array];
  _readsPops = [NSMutableArray array];
  CGFloat y = kRowGap;

  RDLPlaceRow(_defaultsButton, y - 4, 0);
  y = RDLPlaceRow(_parametersHeading, y, 22);
  CGFloat left = NSMinX([_parametersHeading frame]);
  _prompts = [[RDLParameterPrompts alloc] initWithFrame:NSMakeRect(left, y, NSWidth([_noParametersLabel frame]), 0)
                                               document:_context.document];
  // One column: the panel scrolls.
  _prompts.columnHeight = 0;
  __weak RDLRenderInputsEditor *weakSelf = self;
  _prompts.whenValueGiven = ^{
    [weakSelf rebuildPrompts];
  };
  CGFloat asked = [_prompts reload];
  BOOL noneAsked = [_prompts askedCount] == 0;
  [_noParametersLabel setHidden:!noneAsked];
  if (noneAsked) {
    [_noParametersLabel setStringValue:[report.parameters count] ? @"This report asks for no parameters."
                                                                 : @"This report has no parameters."];
    y = RDLPlaceRow(_noParametersLabel, y, 22);
  } else {
    [_prompts setFrameOrigin:NSMakePoint(left, y)];
    [_stack addSubview:_prompts];
    y += asked + kRowGap;
  }

  y = [self placeReaderRowsAtY:y + kRowGap];

  y += kRowGap;
  y = RDLPlaceRow(_dataHeading, y, 18);
  y = RDLPlaceRow(_dataExplanation, y, 20);
  [_noDataLabel setHidden:[report.dataSources count] > 0];
  if ([report.dataSources count] == 0)
    y = RDLPlaceRow(_noDataLabel, y, 22);
  NSMutableArray<RDLDataSource *> *sources = [NSMutableArray array];
  for (RDLDataSource *source in report.dataSources) {
    [sources addObject:source];
    y = [self addRowForSource:source atY:y];
  }
  _sources = sources;

  [_stack setFrameSize:NSMakeSize(NSWidth([_stack frame]), y + kRowGap)];
  [_scroll setDocumentView:_stack];
}

- (CGFloat)placeReaderRowsAtY:(CGFloat)y {
  RDLDocument *document = _context.document;
  RDLStringTable *text = [document stringTable];
  y = RDLPlaceRow(_readerHeading, y, 20);
  RDLPlaceRow(_languageLabel, y + 4, 0);
  y = RDLPlaceRow(_languageBox, y, 28);
  [_languageBox addItemsWithObjectValues:text.localizations ?: @[]];
  [_languageBox setStringValue:document.previewLanguage ?: @""];
  [[_languageBox cell] setPlaceholderString:[NSString stringWithFormat:@"this Mac's (%@)", RDLHostLanguage()]];
  [_readerWhereLabel setStringValue:text == nil
                                        ? @"No localized text: no Strings beside the report."
                                        : [NSString stringWithFormat:@"Text in %@ (the report's Strings dataset).",
                                                                     [text.localizations componentsJoinedByString:@", "]]];
  return RDLPlaceRow(_readerWhereLabel, y, 20);
}

// A provider this kit can't read (e.g. SQL) is shown as written and left alone.
- (CGFloat)addRowForSource:(RDLDataSource *)source atY:(CGFloat)y {
  RDLDataProviderKind kind = source.providerKind;
  NSString *inlineText = source.keptData;
  NSString *document = source.documentPath;
  NSTextField *what = [self rowFrom:_sourceTitlePrototype atY:y];
  [what setStringValue:[NSString stringWithFormat:@"%@  ·  %@", source.name ?: @"", source.dataProvider ?: @"Unknown"]];
  y += 16;

  // A report may keep sample rows and name the real document; this picks which one renders.
  NSInteger index = (NSInteger)[_documentFields count];
  NSPopUpButton *which = [self rowFrom:_readsPopPrototype atY:y];
  if ([inlineText length] == 0 && [which indexOfItemWithTag:RDLDocumentSourceEmbedded] >= 0)
    [which removeItemAtIndex:[which indexOfItemWithTag:RDLDocumentSourceEmbedded]];
  RDLDocumentSource reads = source.documentSource;
  if ([which indexOfItemWithTag:reads] >= 0)
    [which selectItemAtIndex:[which indexOfItemWithTag:reads]];
  [which setEnabled:kind != RDLDataProviderKindUnspecified && [which numberOfItems] > 1];
  [which setTag:index];
  [_readsPops addObject:which];
  y += 26;

  NSTextField *field = [self rowFrom:_documentFieldPrototype atY:y];
  [field setStringValue:document ?: @""];
  [field setTag:index];
  if ([inlineText length])
    [[field cell] setPlaceholderString:@"kept in the report"];
  [field setToolTip:source.connectString ?: @""];
  NSButton *choose = [self rowFrom:_chooseButtonPrototype atY:y];
  [choose setTag:index];
  if (kind == RDLDataProviderKindUnspecified) {
    [field setEditable:NO];
    [field setStringValue:source.connectString ?: @""];
    [choose setEnabled:NO];
  }
  [_documentFields addObject:field];
  [_documentsAsFound addObject:document ?: @""];
  return y + 28;
}

- (RDLDocumentSource)sourceReadsAtIndex:(NSUInteger)index {
  if (index >= [_readsPops count])
    return RDLDocumentSourceUnspecified;
  NSInteger tag = [[_readsPops[index] selectedItem] tag];
  return tag == RDLDocumentSourceEmbedded ? RDLDocumentSourceEmbedded : RDLDocumentSourceFile;
}

- (NSArray<NSPopUpButton *> *)readsPops {
  return [_readsPops copy] ?: @[];
}

- (NSArray<NSTextField *> *)documentFields {
  return [_documentFields copy] ?: @[];
}

- (void)rebuildPrompts {
  CGFloat was = NSHeight([_prompts frame]);
  CGFloat now = [_prompts reload];
  CGFloat moved = now - was;
  if (fabs(moved) < 0.5)
    return;
  CGFloat below = NSMaxY([_prompts frame]);
  for (NSView *v in [_stack subviews]) {
    if (v == _prompts || NSMinY([v frame]) < below - 0.5)
      continue;
    [v setFrameOrigin:NSMakePoint(NSMinX([v frame]), NSMinY([v frame]) + moved)];
  }
  [_stack setFrameSize:NSMakeSize(NSWidth([_stack frame]), NSHeight([_stack frame]) + moved)];
}

#pragma mark - Choosing a file

- (void)chooseDocument:(id)sender {
  NSInteger which = [sender isKindOfClass:[NSControl class]] ? [(NSControl *)sender tag] : -1;
  if (which < 0 || which >= (NSInteger)[_documentFields count])
    return;
  NSOpenPanel *panel = [NSOpenPanel openPanel];
  [panel setCanChooseFiles:YES];
  [panel setCanChooseDirectories:NO];
  [panel setAllowsMultipleSelection:NO];
  [panel setTitle:@"Choose the document this data source reads"];
  if ([panel runModal] != NSModalResponseOK)
    return;
  NSString *path = [[panel URL] path];
  if ([path length] == 0)
    return;
  [_documentFields[(NSUInteger)which] setStringValue:[_context.document pathNamingDocument:path]];
  NSPopUpButton *reads = which < (NSInteger)[_readsPops count] ? _readsPops[(NSUInteger)which] : nil;
  if ([reads indexOfItemWithTag:RDLDocumentSourceFile] >= 0)
    [reads selectItemAtIndex:[reads indexOfItemWithTag:RDLDocumentSourceFile]];
}

- (void)useReportDefaults:(id)sender {
  RDL_UNUSED(sender);
  [_context.document clearGivenParameterValues];
  [self rebuildPrompts];
}

#pragma mark - Leaving

- (void)accept:(id)sender {
  RDL_UNUSED(sender);
  [NSApp stopModalWithCode:NSModalResponseOK];
}

- (void)cancel:(id)sender {
  RDL_UNUSED(sender);
  [NSApp stopModalWithCode:NSModalResponseCancel];
}

// The report is only written by -apply, so restoring the values is all there is to undo.
- (void)putValuesBack {
  RDLDocument *document = _context.document;
  [document clearGivenParameterValues];
  for (NSString *name in _paramsAsFound)
    [document setParamValue:_paramsAsFound[name] forName:name];
  for (NSString *name in _multiParamsAsFound)
    [document setParamValues:_multiParamsAsFound[name] forName:name];
}

- (BOOL)apply {
  _context.document.previewLanguage = [[_languageBox stringValue]
      stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  BOOL any = NO;
  [_context.editor beginGroup:@"Data Documents"];
  for (NSUInteger i = 0; i < [_sources count] && i < [_documentFields count]; i++) {
    RDLDataSource *source = _sources[i];
    if (source.providerKind == RDLDataProviderKindUnspecified)
      continue;
    NSString *document = [[_documentFields[i] stringValue]
        stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    BOOL sameFile = [document isEqualToString:_documentsAsFound[i]];
    BOOL sameSay = source.documentSource == [self sourceReadsAtIndex:i];
    if (sameFile && sameSay)
      continue;
    // Both the file and the embedded rows are kept; only which one is read changes.
    [_context.editor setProvider:source.dataProvider
                   connectString:[source connectStringNamingDocument:document
                                                             reading:[self sourceReadsAtIndex:i]]
                    ofDataSource:source];
    any = YES;
  }
  [_context.editor endGroup];
  RDL_UNUSED(any);
  return YES;
}

@end
