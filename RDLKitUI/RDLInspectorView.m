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

// The class's methods are in five files: this one makes it and lays its sections out; RDLInspectorBindings.m, RDLInspectorFill.m, RDLInspectorApply.m and RDLInspectorPaper.m the rest, as categories.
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
  // Only what this pane observes: a blanket removal also takes the
  // registrations its text views and fields made for it as their
  // delegate, and their -textDidChange: and -controlText... never came.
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

// The nine sections -- every label, field, popup and their fixed frames --
// are RDLInspectorSections.xib, as nine top-level views plus the kind label.
// Which of them is shown, and where each one sits, stays in -stackBoxes:
// below, because that depends on what is selected.
- (void)buildSections {
  NSNib *nib = [[NSNib alloc] initWithNibNamed:@"RDLInspectorSections"
                                        bundle:RDLKitUIBundle()];
  [nib instantiateWithOwner:self topLevelObjects:NULL];
  // A nib's top-level view has no meaningful frame origin: Interface Builder
  // normalises it to (0,0) and records where it sits on the canvas instead. So
  // the label is placed here, the way -stackBoxes: places the sections.
  [_kindLabel setFrame:NSMakeRect(10, 8, 240, 16)];
  [self addSubview:_kindLabel];
  // The page popup lists the kit's standard paper sizes, which the XIB has no
  // way to know; the dataset popups are filled per report in -reload.
  for (RDLPaperSize *size in [RDLPage standardSizes])
    [_pagePop addItemWithTitle:size.name];
  // Last, for a page that is none of them; choosing it changes nothing.
  [_pagePop addItemWithTitle:@"Custom"];
  [_orientationPop addItemWithTitle:@"Portrait"];
  [_orientationPop addItemWithTitle:@"Landscape"];
  [_unitPop addItemWithTitle:@"Inches"];
  [_unitPop addItemWithTitle:@"Centimeters"];
  // f(x) is a picture, not two letters and two brackets: at 24 points wide the
  // title is the platform's to draw, and GNUstep draws its own instead.
  for (NSButton *b in @[ _valueExprButton, _fontExprButton, _colorExprButton, _formatExprButton,
                         _languageExprButton, _docLanguageExprButton,
                         _rectBGExprButton, _sizeExprButton, _textBGExprButton,
                         _padLeftExprButton, _padRightExprButton, _padTopExprButton,
                         _padBottomExprButton, _lineWidthExprButton, _hiddenExprButton,
                         _hyperlinkExprButton, _pageBreakDisabledExprButton, _pageNameExprButton,
                         _initialPageNameExprButton, _noRowsMessageExprButton, _noDataMessageExprButton,
                         _imageValueExprButton, _subreportNoRowsExprButton ])
    RDLSetToolbarIcon(b, RDLToolbarGlyphExpression);
  // One list, kept once: -stackBoxes: hides everything in it and then shows
  // the sections the selection calls for. It used to be written out twice, and
  // a section missing from the second copy stayed on screen under the next
  // selection -- two inspectors drawn over each other.
  _sections = @[ _docBox, _paperBox, _bandBox, _printBox, _geoBox, _textBox, _lineBox, _rectBox, _imageBox,
                 _textOptionsBox, _textStyleBox, _subreportBox, _chartBox, _chartOptionsBox, _tablixBox, _tablixOptionsBox,
                 _cellBox, _nameBox, _visibilityBox, _linkBox, _keepBox, _pageBox, _styleRestBox ];
  for (NSView *box in _sections)
    [self addSubview:box];
  [self declareBindings];
  [self declareRestOfStyle];
}

// A button that opens a sort says how many keys it holds, since a sort is
// otherwise invisible from here.
- (void)syncSortingButton:(NSButton *)button count:(NSUInteger)count {
  [button setTitle:count ? [NSString stringWithFormat:@"Sorting (%lu)…", (unsigned long)count] : @"Sorting…"];
}

- (void)syncFiltersButton:(NSButton *)button count:(NSUInteger)count {
  [button setTitle:count ? [NSString stringWithFormat:@"Filters (%lu)…", (unsigned long)count] : @"Filters…"];
}

// The rows of a tablix, sorted before any group sees them.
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

// A chart's series, and its axes, in panels of their own: a chart may have
// several of each, and there are a dozen settings to each.
- (void)editChartSeries:(id)sender {
  (void)sender;
  RDLItem *item = [_context selectedItem];
  if (![item isKindOfClass:[RDLChart class]])
    return;
  if ([RDLChartSeriesEditor runForChart:(RDLChart *)item context:_context])
    [self reload];
}

// A Custom palette's colours, in order; each a colour or an expression.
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

// A chart is a data region too, and RDL filters it in the same terms. The
// tablix opens the same panel from its own editor; this is the chart's way in.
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

// Whether the report this names has actually been found, said in the one place
// a person is looking when it has not: a subreport whose file is missing draws
// as "Error: Subreport could not be shown", and this is why.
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

// The subreport's contents belong to another file, so this asks whoever owns
// windows to open it. Sent up the responder chain rather than done here: an
// inspector has no business opening documents, and the window that does is
// what knows where to put the second one.
- (void)openSubreportDocument:(id)sender {
  (void)sender;
  [NSApp sendAction:@selector(editSubreport:) to:nil from:self];
}

// What this report hands to the subreport. One undoable step, like the filter
// panel: the whole array goes back at once.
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

// An edit the inspector itself just made comes back as a notification. Filling
// the fields again from the model would fight the user's cursor, so only
// reload when the change was not a property edit of what is already shown.
- (void)documentDidChange:(NSNotification *)note {
  RDLChange *change = [note userInfo][RDLChangeKey];
  if (_applying && change.scope == RDLChangeScopeItem && change.item == [_context selectedItem] &&
      [change.keys count] > 0)
    return;
  [self reload];
}

// The rows a table keeps, in the panel every data region filters through.
// Report Builder has this in Tablix Properties; here the region's properties
// are the inspector, which is where the chart's filters are too.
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
