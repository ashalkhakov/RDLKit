#import "RDLInspectorView.h"
#import "RDLKitUIBundle.h"
#import "RDLBordersEditor.h"
#import "RDLTablixStructure.h"
#import "RDLChange.h"
#import "RDLEditor.h"
#import "RDLItemFactory.h"
#import "RDLSelection.h"
#import "RDLEditingContext.h"
#import "RDLKit.h"
#import "RDLToolbarIcons.h"
#import "RDLFilterEditor.h"
#import "RDLSortEditor.h"
#import "RDLChartAxisEditor.h"
#import "RDLChartSeriesEditor.h"
#import "RDLValueListEditor.h"
#import "RDLEmbeddedImages.h"
#import "RDLEmbeddedImagesEditor.h"
#import "RDLCodeEditor.h"
#import "RDLVariablesEditor.h"
#import "RDLStylePanel.h"
#import "RDLSubreportParametersEditor.h"
#import "RDLExpressionHelper.h"
#import "RDLInspectorFields.h"
#import "RDLRichTextCodec.h"
#import "RDLExpressionField.h"
#import "RDLExpressionEditor.h"
#import "RDLRichTextEditor.h"
#import "RDLTextAttributes.h"
#import "RDLInspectorViewParts.h"

// Layout and sections; the rest is in the RDLInspectorBindings/Fill/Apply/Paper categories.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wincomplete-implementation"
#pragma clang diagnostic ignored "-Wprotocol"
@implementation RDLInspectorView

- (instancetype)initWithFrame:(NSRect)frame context:(RDLEditingContext *)context {
  self = [super initWithFrame:frame];
  if (self)
    [self setContext:context];
  return self;
}

- (void)setContext:(RDLEditingContext *)context {
  if (_context == context)
    return;
  // Only this name: a blanket removal also dropped the registrations its fields made for it as delegate.
  [[NSNotificationCenter defaultCenter] removeObserver:self name:RDLDocumentDidChangeNotification object:nil];
  [[NSNotificationCenter defaultCenter] removeObserver:self name:RDLSelectionDidChangeNotification object:nil];
  _context = context;
  if (context == nil)
    return;
  if (_kindLabel == nil)
    [self buildSections];
  [[NSNotificationCenter defaultCenter] addObserver:self
                                           selector:@selector(documentDidChange:)
                                               name:RDLDocumentDidChangeNotification
                                             object:context.document];
  [[NSNotificationCenter defaultCenter] addObserver:self
                                           selector:@selector(reload)
                                               name:RDLSelectionDidChangeNotification
                                             object:context.selection];
  [self reload];
}

- (void)buildSections {
  NSNib *nib = [[NSNib alloc] initWithNibNamed:@"RDLInspectorSections"
                                        bundle:RDLKitUIBundle()];
  [nib instantiateWithOwner:self topLevelObjects:NULL];
  // IB normalises a nib top-level view's origin to (0,0), so the label is placed here.
  [_kindLabel setFrame:NSMakeRect(10, 8, 240, 16)];
  [self addSubview:_kindLabel];
  // Paper sizes come from the kit, which the XIB can't know.
  for (RDLPaperSize *size in [RDLPage standardSizes])
    [_pagePop addItemWithTitle:size.name];
  // Choosing it changes nothing.
  [_pagePop addItemWithTitle:@"Custom"];
  [_orientationPop addItemWithTitle:@"Portrait"];
  [_orientationPop addItemWithTitle:@"Landscape"];
  [_unitPop addItemWithTitle:@"Inches"];
  [_unitPop addItemWithTitle:@"Centimeters"];
  // An image: GNUstep draws its own default title in a 24-point button.
  for (NSButton *b in @[ _valueExprButton, _fontExprButton, _colorExprButton, _formatExprButton,
                         _languageExprButton, _docLanguageExprButton,
                         _rectBGExprButton, _sizeExprButton, _textBGExprButton,
                         _padLeftExprButton, _padRightExprButton, _padTopExprButton,
                         _padBottomExprButton, _lineWidthExprButton, _hiddenExprButton,
                         _hyperlinkExprButton, _pageBreakDisabledExprButton, _pageNameExprButton,
                         _initialPageNameExprButton, _noRowsMessageExprButton, _noDataMessageExprButton,
                         _imageValueExprButton, _subreportNoRowsExprButton, _codeValueExprButton, _codeResolutionExprButton ])
    RDLSetToolbarIcon(b, RDLToolbarGlyphExpression);
  // One list: a section missing from a second copy stayed on screen under the next selection.
  _sections = @[ _docBox, _paperBox, _bandBox, _printBox, _geoBox, _textBox, _lineBox, _rectBox, _imageBox, _codeBox,
                 _textOptionsBox, _textStyleBox, _subreportBox, _chartBox, _chartOptionsBox, _tablixBox, _tablixOptionsBox,
                 _cellBox, _nameBox, _visibilityBox, _linkBox, _keepBox, _pageBox, _styleRestBox ];
  for (NSView *box in _sections)
    [self addSubview:box];
  [self declareBindings];
  [self declareRestOfStyle];
}

- (void)syncSortingButton:(NSButton *)button count:(NSUInteger)count {
  [button setTitle:count ? [NSString stringWithFormat:@"Sorting (%lu)…", (unsigned long)count] : @"Sorting…"];
}

- (void)syncFiltersButton:(NSButton *)button count:(NSUInteger)count {
  [button setTitle:count ? [NSString stringWithFormat:@"Filters (%lu)…", (unsigned long)count] : @"Filters…"];
}

- (void)editTablixSorting:(id)sender {
  (void)sender;
  RDLItem *item = [_context selectedItem];
  if (![item isKindOfClass:[RDLTablix class]])
    return;
  RDLTablix *tablix = (RDLTablix *)item;
  RDLDataSet *ds = [_context.report dataSetNamed:tablix.dataSetName];
  NSArray<RDLSortExpression *> *edited =
      [RDLSortEditor runForSortExpressions:tablix.sortExpressions
                                     title:tablix.name
                                    fields:[(ds ?: [_context.report.dataSets firstObject]) fieldNames]
                                    report:_context.report];
  if (edited == nil || RDLSortExpressionsEqual(edited, tablix.sortExpressions))
    return;
  [_context.editor setValue:[edited mutableCopy] forKeyPath:@"sortExpressions" ofItem:tablix];
  [self reload];
}

- (void)editChartSeries:(id)sender {
  (void)sender;
  RDLItem *item = [_context selectedItem];
  if (![item isKindOfClass:[RDLChart class]])
    return;
  if ([RDLChartSeriesEditor runForChart:(RDLChart *)item context:_context])
    [self reload];
}

- (void)editCustomColors:(id)sender {
  (void)sender;
  RDLItem *item = [_context selectedItem];
  if (![item isKindOfClass:[RDLChart class]])
    return;
  RDLChart *chart = (RDLChart *)item;
  NSArray<RDLValue *> *edited =
      [RDLValueListEditor runForValues:chart.customPaletteColors
                                 title:[NSString stringWithFormat:@"Custom Colours — %@", chart.name ?: @"Chart"]
                               heading:@"The series are drawn in these colours, in turn."
                               context:RDLExpressionContextColor
                                report:_context.report];
  if (edited == nil || RDLValueListsEqual(edited, chart.customPaletteColors))
    return;
  [_context.editor setValue:[edited mutableCopy] forKeyPath:@"customPaletteColors" ofItem:chart];
  [self reload];
}

- (void)editChartAxes:(id)sender {
  (void)sender;
  RDLItem *item = [_context selectedItem];
  if (![item isKindOfClass:[RDLChart class]])
    return;
  if ([RDLChartAxisEditor runForChart:(RDLChart *)item context:_context])
    [self reload];
}

- (void)editChartFilters:(id)sender {
  (void)sender;
  RDLItem *item = [_context selectedItem];
  if (![item isKindOfClass:[RDLChart class]])
    return;
  RDLChart *chart = (RDLChart *)item;
  RDLDataSet *ds = [_context.report dataSetNamed:chart.dataSetName];
  NSArray<RDLFilter *> *edited =
      [RDLFilterEditor runForFilters:chart.filters
                               title:chart.name
                              fields:[(ds ?: [_context.report.dataSets firstObject]) fieldNames]
                              report:_context.report];
  if (edited == nil)
    return;
  [_context.editor setValue:[edited mutableCopy] forKeyPath:@"filters" ofItem:chart];
}

// Explains why a subreport draws as "Error: Subreport could not be shown".
- (void)fillSubreportStatus:(RDLSubreport *)sub {
  if ([sub.reportName length] == 0) {
    [_subreportStatusLabel setStringValue:@"No report named yet."];
    return;
  }
  if (sub.definition != nil) {
    NSUInteger declared = [sub.definition.parameters count];
    [_subreportStatusLabel
        setStringValue:[NSString stringWithFormat:@"Found. %lu parameter%s declared, %lu passed.",
                                                  (unsigned long)declared, declared == 1 ? "" : "s",
                                                  (unsigned long)[sub.parameters count]]];
    return;
  }
  [_subreportStatusLabel setStringValue:@"Not loaded yet — save this report, then Edit Subreport."];
}

// Sent up the responder chain; the window that opens documents knows where to put it.
- (void)openSubreportDocument:(id)sender {
  (void)sender;
  [NSApp sendAction:@selector(editSubreport:) to:nil from:self];
}

- (void)editSubreportParameters:(id)sender {
  (void)sender;
  RDLItem *item = [_context selectedItem];
  if (![item isKindOfClass:[RDLSubreport class]])
    return;
  RDLSubreport *sub = (RDLSubreport *)item;
  NSArray<RDLSubreportParameter *> *edited =
      [RDLSubreportParametersEditor runForSubreport:sub inReport:_context.report];
  if (edited == nil)
    return;
  [_context.editor setValue:[edited mutableCopy] forKeyPath:@"parameters" ofItem:sub];
  [self reload];
}

- (void)dealloc {
  [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (BOOL)isFlipped {
  return YES;
}

// The inspector's own edits come back as notifications; reloading would fight the cursor.
- (void)documentDidChange:(NSNotification *)note {
  RDLChange *change = [note userInfo][RDLChangeKey];
  if (_applying && change.scope == RDLChangeScopeItem && change.item == [_context selectedItem] &&
      [change.keys count] > 0)
    return;
  [self reload];
}

- (void)editTablixFilters:(id)sender {
  (void)sender;
  RDLItem *item = [_context selectedItem];
  if (![item isKindOfClass:[RDLTablix class]])
    return;
  RDLTablix *tablix = (RDLTablix *)item;
  RDLDataSet *ds = [_context.report dataSetNamed:tablix.dataSetName];
  NSArray<RDLFilter *> *edited =
      [RDLFilterEditor runForFilters:tablix.filters
                               title:tablix.name
                              fields:[(ds ?: [_context.report.dataSets firstObject]) fieldNames]
                              report:_context.report];
  if (edited == nil)
    return;
  [_context.editor setValue:[edited mutableCopy] forKeyPath:@"filters" ofItem:tablix];
}

@end
#pragma clang diagnostic pop
