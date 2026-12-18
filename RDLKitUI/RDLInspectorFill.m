/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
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

// The delegate methods the class says it answers are answered here.
#pragma clang diagnostic ignored "-Wobjc-protocol-method-implementation"

@implementation RDLInspectorView (RDLFill)

#pragma mark - Fill (model → UI)

// Which of the sections this tab is for. A thing's attributes are what it is
// -- its name, where it sits, what it says, what data it reads, whether it
// shows -- and its style is how it looks. One class serves both tabs, so the
// list is filtered here rather than assembled twice.
- (NSArray *)sectionsFor:(NSArray *)boxes ofItem:(RDLItem *)item {
  if (self.shows != RDLInspectorShowsStyle) {
    NSMutableArray *attributes = [boxes mutableCopy];
    for (NSView *styleOnly in [self styleSectionsOfItem:item])
      [attributes removeObjectIdenticalTo:styleOnly];
    return attributes;
  }
  NSMutableArray *style = [NSMutableArray array];
  for (NSView *box in [self styleSectionsOfItem:item])
    if ([boxes indexOfObjectIdenticalTo:box] != NSNotFound || box == self.textStyleBox ||
        box == self.styleRestBox)
      [style addObject:box];
  return style;
}

// The sections that are about how a thing looks. A line is drawn with its
// border and nothing else, so its own section is style; a cell is styled
// through what it holds, so that one is too.
- (NSArray<NSView *> *)styleSectionsOfItem:(RDLItem *)item {
  NSMutableArray<NSView *> *style = [NSMutableArray array];
  if ([item isKindOfClass:[RDLTextbox class]])
    [style addObject:self.textStyleBox];
  if ([item isKindOfClass:[RDLLine class]])
    [style addObject:self.lineBox];
  if ([item isKindOfClass:[RDLRectangle class]])
    [style addObject:self.rectBox];
  [style addObject:self.cellBox];
  // The rest of a style is a section of its own now; the More Style button it
  // replaced is gone, and the panel behind it is reached from Background
  // Image… for the one setting that is an object rather than a value.
  if (item != nil)
    [style addObject:self.styleRestBox];
  return style;
}

// What is wrong with the name that was typed, under the field, or nothing at
// all when there is nothing wrong. It clears as soon as another item is shown
// or a name is taken, so it is always about what is in the box now.
- (void)sayAboutTheName:(NSString *)why {
  [self.nameHintLabel setStringValue:why ?: @""];
}

- (void)stackBoxes:(NSArray *)boxes {
  for (NSView *v in _sections)
    [v setHidden:YES];
  CGFloat y = 28;
  for (NSView *v in boxes) {
    [v setHidden:NO];
    NSRect f = [v frame];
    f.origin.y = y;
    [v setFrame:f];
    y += NSHeight(f) + 8;
  }
  [self setFrameSize:NSMakeSize(NSWidth(self.frame), MAX(y + 8, NSHeight([[self superview] frame])))];
}

- (void)rebuildDatasetPop:(NSPopUpButton *)pop selecting:(NSString *)name {
  [pop removeAllItems];
  for (RDLDataSet *ds in self.context.report.dataSets)
    [pop addItemWithTitle:ds.name];
  if (name && [pop itemWithTitle:name])
    [pop selectItemWithTitle:name];
}

// Applied once the XIB's objects exist.
- (void)awakeFromNib {
  [super awakeFromNib];
  [self applyExpressionContexts];
}

// Every measurement box says which unit it is in, because "0.5" means two very
// different rectangles in the two of them.
- (void)syncUnitLabels {
  NSString *abbr = RDLAbbreviationForReportUnit(self.context.report.unit);
  NSDictionary *titles = @{
    @"headerHLabel" : @"Header",
    @"bodyHLabel" : @"Body",
    @"footerHLabel" : @"Footer",
    @"paperWidthLabel" : @"Width",
    @"paperHeightLabel" : @"Height",
    @"leftMarginLabel" : @"Left",
    @"rightMarginLabel" : @"Right",
    @"topMarginLabel" : @"Top",
    @"bottomMarginLabel" : @"Bottom",
    @"columnSpacingLabel" : @"Spacing",
    @"cellRowHeightLabel" : @"Row height",
    @"bandHeightLabel" : @"Height",
    @"cellWidthLabel" : @"Column width",
    @"tablixHeaderLabel" : @"Header",
    @"tablixRowLabel" : @"Row"
  };
  for (NSString *key in titles) {
    NSTextField *label = [self valueForKey:key];
    [label setStringValue:[NSString stringWithFormat:@"%@ %@", titles[key], abbr]];
  }
}

- (void)reload {
  if (_reloading)
    return;
  _reloading = YES;
  [self syncUnitLabels];
  RDLReport *report = self.context.report;
  RDLSelection *sel = self.context.selection;
  RDLItem *it = [self.context selectedItem];
  RDLBand *band = sel.scope == RDLSelectionScopeBand ? [report bandWithKey:sel.bandKey] : nil;
  // The Report tab shows the document's own fields whatever is selected, which
  // is the same branch the shared inspector falls to when nothing is.
  if (self.shows == RDLInspectorShowsReport) {
    it = nil;
    band = nil;
  }

  if (it != nil) {
    // An item that is the contents of a tablix cell has no geometry of its
    // own: MS-RDL ignores Top/Left/Height/Width inside CellContents, and the
    // cell decides both. Offering the boxes would be offering to change
    // numbers nothing reads.
    RDLTablix *cellTablix = nil;
    RDLTablixCell *cell = [report cellContainingItem:it tablix:&cellTablix];
    BOOL inCell = cell != nil;
    [self.kindLabel setStringValue:inCell
                                   ? [NSString stringWithFormat:@"%@ · %@ · in %@",
                                                                it.rdlElementName, it.name,
                                                                cellTablix.name ?: @"a table"]
                                   : [NSString stringWithFormat:@"%@ · %@", it.rdlElementName,
                                                                it.name]];
    [self.nameField setStringValue:it.name ?: @""];
    [self sayAboutTheName:nil];
    // Its name, which an item in a cell has too; its geometry, which it does not.
    NSMutableArray *boxes = [NSMutableArray arrayWithObject:self.nameBox];
    if (!inCell)
      [boxes addObject:self.geoBox];
    // The dataset popups are populated from the report before filling, since
    // their contents depend on it rather than being fixed at build time.
    if ([it isKindOfClass:[RDLTextbox class]]) {
      [boxes addObject:self.textBox];
      [boxes addObject:self.textOptionsBox];
      // What the box says, on one line: its runs as the rich-text editor shows
      // them, with each expression tinted as a pill. Read-only, because a line
      // of tinted runs cannot be typed back -- f(x) beside it opens the editor
      // that can edit all of it, which is the one worth having for text that
      // may carry formatting and expressions at once.
      [self.valueField setEditable:NO];
      [self.valueField setSelectable:YES];
      [self.valueField setAttributedStringValue:[RDLRichTextCodec oneLineForItem:(RDLTextbox *)it]];
      [self.valueField setToolTip:@"What this text box says. Edit it with f(x)."];
      [self.valueExprButton setEnabled:YES];
      [self.valueExprButton setToolTip:@"Edit the text, its formatting and its expressions"];
      [self rebuildHideDuplicatesPopFor:(RDLTextbox *)it];
    } else if ([it isKindOfClass:[RDLLine class]]) {
      [boxes addObject:self.lineBox];
    } else if ([it isKindOfClass:[RDLRectangle class]]) {
      [boxes addObject:self.rectBox];
    } else if ([it isKindOfClass:[RDLImage class]]) {
      [boxes addObject:self.imageBox];
      [self rebuildEmbeddedImagePopFor:(RDLImage *)it];
    } else if ([it isKindOfClass:[RDLSubreport class]]) {
      [boxes addObject:self.subreportBox];
      [self fillSubreportStatus:(RDLSubreport *)it];
    } else if ([it isKindOfClass:[RDLChart class]]) {
      [boxes addObject:self.chartBox];
      [boxes addObject:self.chartOptionsBox];
      [self rebuildDatasetPop:self.chartDatasetPop selecting:[(RDLChart *)it dataSetName]];
    } else if ([it isKindOfClass:[RDLTablix class]]) {
      [boxes addObject:self.tablixBox];
      [boxes addObject:self.tablixOptionsBox];
      [self syncSortingButton:self.tablixSortingButton count:[[(RDLTablix *)it sortExpressions] count]];
      // The count, because a filter is otherwise invisible from here and a
      // table that shows nothing is a mystery worth one word.
      [self syncFiltersButton:self.tablixFiltersButton count:[[(RDLTablix *)it filters] count]];
      [self rebuildDatasetPop:self.tablixDatasetPop selecting:[(RDLTablix *)it dataSetName]];
      [self fillRowHeightsOfTablix:(RDLTablix *)it];
    }
    [boxes addObjectsFromArray:[self commonBoxesForItem:it]];
    // The rest of a style is a section of the Style tab now, so the button
    // that used to open it in a panel is not stacked anywhere.
    [boxes addObject:self.styleRestBox];
    [self syncDependentControls];
    [self rebuildTogglePopFor:it];
    // An item in a tablix cell: the column it is in, whose width is the cell's.
    NSUInteger cellRow = 0, cellColumn = 0;
    if (cell != nil && [cellTablix getRow:&cellRow column:&cellColumn ofCell:cell] &&
        [self fillColumn:(NSInteger)cellColumn ofTablix:cellTablix]) {
      [self fillRow:(NSInteger)cellRow ofTablix:cellTablix];
      // A text box and a rectangle carry the button in their own sections, and
      // a line's border is the line, edited in its section.
      BOOL ownSectionHasBorders = [it isKindOfClass:[RDLTextbox class]] ||
                                  [it isKindOfClass:[RDLRectangle class]] ||
                                  [it isKindOfClass:[RDLLine class]];
      [self showCellBorders:!ownSectionHasBorders];
      [boxes addObject:self.cellBox];
    }
    [self stackBoxes:[self sectionsFor:boxes ofItem:it]];
  } else if (sel.scope == RDLSelectionScopeTablixCell && sel.tablix != nil && self.shows != RDLInspectorShowsReport) {
    // An empty cell: nothing in it to describe, so what is shown is the column
    // it belongs to -- its width -- and the label says where in the table it is.
    [self.kindLabel setStringValue:[NSString stringWithFormat:@"Empty cell · %@ · row %ld, column %ld",
                                                          sel.tablix.name ?: @"table",
                                                          (long)sel.cellRow + 1,
                                                          (long)sel.cellColumn + 1]];
    NSMutableArray *boxes = [NSMutableArray array];
    NSInteger bodyColumn = [RDLTablixGeometry bodyColumnOf:sel.tablix
                                             forGridColumn:(NSUInteger)MAX(sel.cellColumn, 0)];
    if (bodyColumn >= 0 && [self fillColumn:bodyColumn ofTablix:sel.tablix]) {
      [self fillRow:[RDLTablixGeometry bodyRowOf:sel.tablix forGridRow:(NSUInteger)MAX(sel.cellRow, 0)]
           ofTablix:sel.tablix];
      [self showCellBorders:YES];
      [boxes addObject:self.cellBox];
    }
    [self stackBoxes:boxes];
  } else if (band != nil) {
    [self.kindLabel setStringValue:[RDLItemFactory titleForBandKey:sel.bandKey]];
    BOOL hasStyle = [RDLReport bandKeySupportsBackground:sel.bandKey];
    [self.bandBGField setEditable:hasStyle];
    [self.bandBGField setEnabled:hasStyle];
    [self.bandBGField setStringValue:hasStyle ? (band.style.backgroundColor ?: @"") : @""];
    // The page header and footer choose the pages they appear on; the body is
    // on all of them.
    BOOL pageSection = ![sel.bandKey isEqualToString:@"body"];
    [self stackBoxes:pageSection ? @[ self.bandBox, self.printBox ] : @[ self.bandBox ]];
  } else {
    [self.kindLabel setStringValue:report.name ?: @"Report"];
    [self fillPaper:report.page];
    NSUInteger pictures = [report.embeddedImages count];
    [self.embeddedImagesButton setTitle:pictures ? [NSString stringWithFormat:@"Embedded Images (%lu)…",
                                                                          (unsigned long)pictures]
                                             : @"Embedded Images…"];
    NSUInteger variables = [report.variables count];
    [self.reportVariablesButton
        setTitle:variables ? [NSString stringWithFormat:@"Variables (%lu)…", (unsigned long)variables] : @"Variables…"];
    // The report's own settings belong to the Report tab, and only to it:
    // showing them here as well meant the same fields were editable in two
    // places at once, with nothing to say which was which.
    [self stackBoxes:self.shows == RDLInspectorShowsReport ? @[ self.docBox, self.paperBox ] : @[]];
    // Each tab says what it has to say about the report rather than repeating
    // the Report tab's fields.
    if (self.shows == RDLInspectorShowsAttributes)
      [self.kindLabel setStringValue:@"The report's own settings are in the Report tab."];
    else if (self.shows == RDLInspectorShowsStyle)
      [self.kindLabel setStringValue:@"A report has no style of its own; the page's background is in "
                                 @"the Report tab."];
  }

  [self.bindings fillFromItem:it band:band report:report];
  _reloading = NO;
}

// What MS-RDL lets each kind say. Visibility is every item's; a link is a text
// box's or an image's; KeepTogether is on a text box, a subreport, a rectangle
// and a data region; page breaks and a page name only on a rectangle or a
// data region.
- (NSArray<NSView *> *)commonBoxesForItem:(RDLItem *)it {
  NSMutableArray<NSView *> *boxes = [NSMutableArray arrayWithObject:self.visibilityBox];
  BOOL region = [it isKindOfClass:[RDLRectangle class]] || [it isKindOfClass:[RDLTablix class]] ||
                [it isKindOfClass:[RDLChart class]];
  if ([it isKindOfClass:[RDLTextbox class]] || [it isKindOfClass:[RDLImage class]])
    [boxes addObject:self.linkBox];
  if (region || [it isKindOfClass:[RDLTextbox class]] || [it isKindOfClass:[RDLSubreport class]])
    [boxes addObject:self.keepBox];
  if (region)
    [boxes addObject:self.pageBox];
  return boxes;
}

// The text boxes that could toggle `it`: every one in the report but itself,
// by name, after None. A ToggleItem naming something else -- a text box the
// report no longer has -- is listed too, so showing it does not lose it.
// The scopes a text box can hide repeated values within: the report's
// datasets and groups, by name, and whatever the file names that is not one.
- (void)rebuildHideDuplicatesPopFor:(RDLTextbox *)textbox {
  [self.hideDuplicatesPop removeAllItems];
  [self.hideDuplicatesPop addItemWithTitle:@"Nothing: show every value"];
  NSMutableArray<NSString *> *scopes = [NSMutableArray array];
  NSSet<NSString *> *regions = [NSSet setWithArray:[[[self.context.report allItemsIncludingNested]
      filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(id item, NSDictionary *bindings) {
        (void)bindings;
        return [item isKindOfClass:[RDLDataRegion class]];
      }]] valueForKey:@"name"]];
  for (NSString *scope in [[[self.context.report scopeNames] allObjects] sortedArrayUsingSelector:@selector(compare:)])
    if (![regions containsObject:scope])
      [scopes addObject:scope];
  NSString *current = textbox.hideDuplicates;
  if ([current length] && ![scopes containsObject:current])
    [scopes addObject:current];
  for (NSString *scope in scopes)
    [[self.hideDuplicatesPop menu] addItemWithTitle:scope action:NULL keyEquivalent:@""];
  [self.hideDuplicatesPop selectItemAtIndex:[current length] ? (NSInteger)[scopes indexOfObject:current] + 1 : 0];
}

- (BOOL)applyHideDuplicatesControl:(id)sender item:(RDLItem *)it {
  if (sender != self.hideDuplicatesPop || ![it isKindOfClass:[RDLTextbox class]])
    return NO;
  NSString *scope = [self.hideDuplicatesPop indexOfSelectedItem] > 0 ? [self.hideDuplicatesPop titleOfSelectedItem] : nil;
  NSString *was = [(RDLTextbox *)it hideDuplicates];
  if (!(scope == was || [scope isEqualToString:was]))
    [self.context.editor setValue:scope forKeyPath:@"hideDuplicates" ofItem:it];
  return YES;
}

#pragma mark - Images

- (void)rebuildEmbeddedImagePopFor:(RDLImage *)image {
  [self.imageEmbeddedPop removeAllItems];
  NSArray<RDLEmbeddedImage *> *images = self.context.report.embeddedImages;
  [self.imageEmbeddedPop addItemWithTitle:[images count] ? @"Choose a picture" : @"None in this report"];
  for (RDLEmbeddedImage *embedded in images)
    [[self.imageEmbeddedPop menu] addItemWithTitle:embedded.name ?: @"" action:NULL keyEquivalent:@""];
  RDLEmbeddedImage *shown =
      image.source == RDLImageSourceEmbedded ? [self.context.report embeddedImageNamed:image.value.literal] : nil;
  NSUInteger at = shown ? [images indexOfObjectIdenticalTo:shown] : NSNotFound;
  [self.imageEmbeddedPop selectItemAtIndex:at == NSNotFound ? 0 : (NSInteger)at + 1];
}

- (BOOL)applyEmbeddedImageControl:(id)sender item:(RDLItem *)it {
  if (sender != self.imageEmbeddedPop || ![it isKindOfClass:[RDLImage class]])
    return NO;
  NSInteger chosen = [self.imageEmbeddedPop indexOfSelectedItem];
  RDLValue *chose = [RDLValue literal:[self.imageEmbeddedPop titleOfSelectedItem]];
  if (chosen > 0 && ![chose isEqual:[(RDLImage *)it value]])
    [self.context.editor setValue:chose forKeyPath:@"value" ofItem:it];
  [self reload];
  return YES;
}

- (void)editMoreStyle:(id)sender {
  (void)sender;
  RDLItem *item = [self.context selectedItem];
  if (item != nil && [RDLStylePanel runForItem:item context:self.context])
    [self reload];
}

- (void)editReportCode:(id)sender {
  (void)sender;
  RDLReport *report = self.context.report;
  NSString *edited = [RDLCodeEditor runForCode:report.code
                                         title:[NSString stringWithFormat:@"Code — %@", report.name ?: @"Report"]];
  NSString *code = [edited length] ? edited : nil;
  if (edited == nil || code == report.code || [code isEqualToString:report.code])
    return;
  [self.context.editor setReportValue:code forKeyPath:@"code"];
  [self reload];
}

- (void)editReportVariables:(id)sender {
  (void)sender;
  RDLReport *report = self.context.report;
  NSArray<RDLVariable *> *edited =
      [RDLVariablesEditor runForVariables:report.variables
                                    title:[NSString stringWithFormat:@"Variables — %@", report.name ?: @"Report"]
                                 writable:YES
                                   report:report];
  if (edited == nil || RDLVariablesEqual(edited, report.variables))
    return;
  [self.context.editor setReportValue:[edited mutableCopy] forKeyPath:@"variables"];
  [self reload];
}

- (void)editEmbeddedImages:(id)sender {
  (void)sender;
  if ([RDLEmbeddedImagesEditor runWithContext:self.context])
    [self reload];
}

- (void)importImage:(id)sender {
  (void)sender;
  NSOpenPanel *panel = [NSOpenPanel openPanel];
  [panel setAllowsMultipleSelection:NO];
  [panel setCanChooseDirectories:NO];
  [panel setAllowedFileTypes:@[ @"png", @"jpg", @"jpeg", @"gif", @"bmp" ]];
  if ([panel runModal] != NSModalResponseOK || [[panel URLs] count] == 0)
    return;
  NSError *error = nil;
  if (![self importImageFromURL:[[panel URLs] firstObject] error:&error] && error != nil)
    [[NSAlert alertWithError:error] runModal];
}

- (BOOL)importImageFromURL:(NSURL *)url error:(NSError **)error {
  RDLItem *it = [self.context selectedItem];
  if (![it isKindOfClass:[RDLImage class]])
    return NO;
  RDLEmbeddedImage *embedded = RDLEmbeddedImageFromFile(url, self.context.report.embeddedImages, error);
  if (embedded == nil)
    return NO;
  RDLEditor *editor = self.context.editor;
  [editor beginGroup:@"Import Image"];
  [editor addEmbeddedImage:embedded];
  [editor setValue:@(RDLImageSourceEmbedded) forKeyPath:@"source" ofItem:it];
  [editor setValue:[RDLValue literal:embedded.name] forKeyPath:@"value" ofItem:it];
  [editor endGroup];
  [self reload];
  return YES;
}

- (void)rebuildTogglePopFor:(RDLItem *)it {
  [self.toggleItemPop removeAllItems];
  [self.toggleItemPop addItemWithTitle:@"None"];
  NSMutableArray<NSString *> *names = [NSMutableArray array];
  for (RDLBand *band in [self.context.report allBands])
    for (RDLItem *top in band.items)
      for (RDLItem *candidate in [top itemsIncludingNested])
        if ([candidate isKindOfClass:[RDLTextbox class]] && candidate != it && [candidate.name length] &&
            ![names containsObject:candidate.name])
          [names addObject:candidate.name];
  if ([it.toggleItem length] && ![names containsObject:it.toggleItem])
    [names addObject:it.toggleItem];
  for (NSString *name in names) {
    // addItemWithTitle: would fold a name into one already there.
    [[self.toggleItemPop menu] addItemWithTitle:name action:NULL keyEquivalent:@""];
  }
  if ([it.toggleItem length])
    [self.toggleItemPop selectItemAtIndex:(NSInteger)[names indexOfObject:it.toggleItem] + 1];
  else
    [self.toggleItemPop selectItemAtIndex:0];
}

- (BOOL)applyToggleControl:(id)sender item:(RDLItem *)it {
  if (sender != self.toggleItemPop)
    return NO;
  NSInteger index = [self.toggleItemPop indexOfSelectedItem];
  NSString *name = index > 0 ? [self.toggleItemPop titleOfSelectedItem] : nil;
  if (it != nil && !(name == it.toggleItem || [name isEqualToString:it.toggleItem]))
    [self.context.editor setValue:name forKeyPath:@"toggleItem" ofItem:it];
  return YES;
}

// The width of a tablix's body column, or NO when there is no such column --
// in which case the section is not shown at all rather than shown empty. What
// the column's cells show and how they align are the cells' own, and are edited
// by selecting what is in them.
// A measurement as the inspector shows it: in the report's unit.
- (NSString *)stringFromInches:(CGFloat)inches {
  return [NSString stringWithFormat:@"%.3f", RDLUnitsFromInches(inches, self.context.report.unit)];
}

- (BOOL)fillColumn:(NSInteger)column ofTablix:(RDLTablix *)tablix {
  NSArray<RDLTablixColumn *> *columns = tablix.tablixBody.columns;
  if (column < 0 || column >= (NSInteger)[columns count])
    return NO;
  [self.cellWidthField setStringValue:[self stringFromInches:columns[(NSUInteger)column].width]];
  return YES;
}

- (void)fillRow:(NSInteger)row ofTablix:(RDLTablix *)tablix {
  NSArray<RDLTablixRow *> *rows = tablix.tablixBody.rows;
  [self.cellRowHeightField setStringValue:row >= 0 && row < (NSInteger)[rows count]
                                          ? [self stringFromInches:rows[(NSUInteger)row].height]
                                          : @""];
}

// The two rows a tablix's columns are described by: the heading row and the
// value row. A field is blank where the tablix has no such row -- a
// crosstab's headings are its column groups' headers.
- (void)fillRowHeightsOfTablix:(RDLTablix *)tablix {
  NSArray<RDLTablixRow *> *rows = tablix.tablixBody.rows;
  NSInteger heading = [RDLTablixStructure headingRowOfTablix:tablix];
  NSInteger value = [RDLTablixStructure valueRowOfTablix:tablix];
  [self.tablixHeaderHField setStringValue:heading >= 0 ? [self stringFromInches:rows[(NSUInteger)heading].height] : @""];
  [self.tablixRowHField setStringValue:value >= 0 ? [self stringFromInches:rows[(NSUInteger)value].height] : @""];
}

// A height typed into one of them: that row's, set in place.
- (BOOL)applyRowHeightControl:(id)sender {
  if (sender != self.tablixHeaderHField && sender != self.tablixRowHField)
    return NO;
  RDLItem *it = [self.context selectedItem];
  if (![it isKindOfClass:[RDLTablix class]])
    return YES;
  RDLTablix *tablix = (RDLTablix *)it;
  NSInteger row = sender == self.tablixHeaderHField ? [RDLTablixStructure headingRowOfTablix:tablix]
                                                : [RDLTablixStructure valueRowOfTablix:tablix];
  CGFloat height = RDLInchesFromUnits([[(NSTextField *)sender stringValue] doubleValue], self.context.report.unit);
  if (row >= 0 && height > 0)
    [self.context.editor setTablixRow:(NSUInteger)row height:height ofTablix:tablix];
  return YES;
}

// A column's width typed in: the column the selected cell item, or the selected
// empty cell, is in -- set exactly, and in place.
- (BOOL)applyCellControl:(id)sender {
  if (sender != self.cellWidthField && sender != self.cellRowHeightField)
    return NO;
  RDLSelection *sel = self.context.selection;
  RDLTablix *tablix = nil;
  NSInteger column = -1, row = -1;
  if (sel.scope == RDLSelectionScopeTablixCell && sel.tablix != nil) {
    tablix = sel.tablix;
    column = [RDLTablixGeometry bodyColumnOf:tablix forGridColumn:(NSUInteger)MAX(sel.cellColumn, 0)];
    row = [RDLTablixGeometry bodyRowOf:tablix forGridRow:(NSUInteger)MAX(sel.cellRow, 0)];
  } else {
    RDLTablixCell *cell = [self.context.report cellContainingItem:[self.context selectedItem] tablix:&tablix];
    NSUInteger bodyRow = 0, bodyColumn = 0;
    if (cell != nil && [tablix getRow:&bodyRow column:&bodyColumn ofCell:cell]) {
      column = (NSInteger)bodyColumn;
      row = (NSInteger)bodyRow;
    }
  }
  CGFloat size = RDLInchesFromUnits([[(NSTextField *)sender stringValue] doubleValue], self.context.report.unit);
  if (tablix == nil || size <= 0)
    return YES;
  if (sender == self.cellWidthField && column >= 0)
    [self.context.editor setTablixColumn:(NSUInteger)column width:size ofTablix:tablix];
  else if (sender == self.cellRowHeightField && row >= 0)
    [self.context.editor setTablixRow:(NSUInteger)row height:size ofTablix:tablix];
  return YES;
}

@end
