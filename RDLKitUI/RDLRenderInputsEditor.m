/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLRenderInputsEditor.h"
#import "RDLKitUIBundle.h"
#import "RDLDocument.h"
#import "RDLEditingContext.h"
#import "RDLEditor.h"
#import "RDLKit.h"
#import "RDLPane.h"
#import "RDLParameterPrompts.h"

// The space between one group of rows and the next.
static const CGFloat kRowGap = 8;

// A stack that lays out downwards, as the panes do: without it the first thing
// added ends up at the bottom with the rest above it in reverse.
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
// RDLRenderInputsEditor.xib's stack: the headings and fixed rows, placed
// down it as the report's parameters and sources need, and a prototype of each
// control a data source's rows are made of.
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
  // The sources in the order their rows were built, and the file each one read
  // when the panel opened -- so OK writes only what was changed.
  NSArray<RDLDataSource *> *_sources;
  NSMutableArray<NSTextField *> *_documentFields;
  NSMutableArray<NSString *> *_documentsAsFound;
  NSMutableArray<NSPopUpButton *> *_readsPops;
  // The values as they were when the panel opened. The prompts write straight
  // through to the document as they are used, which is what makes the preview
  // answer at once; Cancel is this going back.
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

// Puts a row of the XIB's at `y` down the stack, and says where the next goes.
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

  // Back to what the report itself says, beside the heading: handy when a
  // value was typed to try something and the question is now what the report
  // does on its own.
  RDLPlaceRow(_defaultsButton, y - 4, 0);
  y = RDLPlaceRow(_parametersHeading, y, 22);
  CGFloat left = NSMinX([_parametersHeading frame]);
  _prompts = [[RDLParameterPrompts alloc] initWithFrame:NSMakeRect(left, y, NSWidth([_noParametersLabel frame]), 0)
                                               document:_context.document];
  // One column however long it grows: the panel scrolls, so a report that asks
  // for eight parameters is eight rows rather than three columns of stubs.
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
  // Why the data is here at all: this kit reads documents on this machine, so
  // where a dataset reads from is as much the reader's to give as a parameter
  // value is. A report that arrives naming `invoices.json` is asking for a
  // file, and this is where it is handed over.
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

// Who the report is for: the language User!Language answers, and the one its
// text is read in -- offered the languages that text is kept in, and saying
// where it was found, so a report that reads no text of its own says so.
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

// One data source: what it is called and reads with, the file it reads, and a
// button to pick one. A provider this kit cannot read is shown as the file has
// it and left alone -- there is no document to choose for a SQL connection.
- (CGFloat)addRowForSource:(RDLDataSource *)source atY:(CGFloat)y {
  RDLDataProviderKind kind = source.providerKind;
  NSString *inlineText = source.keptData;
  NSString *document = source.documentPath;
  NSTextField *what = [self rowFrom:_sourceTitlePrototype atY:y];
  [what setStringValue:[NSString stringWithFormat:@"%@  ·  %@", source.name ?: @"", source.dataProvider ?: @"Unknown"]];
  y += 16;

  // Which of the two it reads. A report worth testing keeps a few
  // representative rows for checking the layout and names the real document as
  // well; this is the say in which of them a render uses, and neither is lost
  // by choosing the other.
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
  [field setDelegate:[_documentFieldPrototype delegate]];
  [field setStringValue:document ?: @""];
  [field setTag:index];
  if ([inlineText length])
    [[field cell] setPlaceholderString:@"kept in the report"];
  [field setToolTip:source.connectString ?: @""];
  NSButton *choose = [self rowFrom:_chooseButtonPrototype atY:y];
  [choose setTag:index];
  if (kind == RDLDataProviderKindUnspecified) {
    // Nothing here can be given a file: it is a connection this kit does not
    // read, kept as the file has it.
    [field setEditable:NO];
    [field setStringValue:source.connectString ?: @""];
    [choose setEnabled:NO];
  }
  [_documentFields addObject:field];
  [_documentsAsFound addObject:document ?: @""];
  return y + 28;
}

// Which of the two the row says it reads: what was chosen, or the file when a
// row offers no choice.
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

// A value given may change what a later parameter accepts, and what is wrong
// with one: the prompts are built again, and the rows below them move with
// whatever height they come out.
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
  // A file chosen is a file to read: choosing one and then finding the render
  // still on the data kept in the report is the kind of thing nobody reports
  // as a bug, they just stop trusting the panel.
  NSPopUpButton *reads = which < (NSInteger)[_readsPops count] ? _readsPops[(NSUInteger)which] : nil;
  if ([reads indexOfItemWithTag:RDLDocumentSourceFile] >= 0)
    [reads selectItemAtIndex:[reads indexOfItemWithTag:RDLDocumentSourceFile]];
}

// Every value given goes, so the report's own defaults are worked out again
// and the prompts show what a reader with no say would see.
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

// Cancel: every value back as it was found. The report itself has not been
// touched -- the documents are only written by -apply -- so this is all there
// is to undo.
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
    // The file and the data kept in the report both stay: what changes is
    // which of them this source reads, so a report can carry its test rows and
    // still be run against the real document.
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
