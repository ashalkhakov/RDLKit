/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLReportDesigner.h"
#import "RDLReportDesignerInternal.h"
#import "RDLKitUIBundle.h"
#import "RDLChange.h"
#import "RDLSelection.h"
#import "RDLPreviewWindow.h"
#import "RDLGroupsView.h"
#import "RDLSourceView.h"
#import "RDLCanvasView.h"
#import "RDLEditingContext.h"
#import "RDLInspectorView.h"
#import "RDLDataView.h"
#import "RDLExpressionHelper.h"
#import "RDLOutlineDataSource.h"
#import "RDLKit.h"
#import "RDLDocument.h"
#import "RDLSamples.h"
#import "RDLCompatibility.h"
#import "RDLTabBadge.h"
#import "RDLDatasetNavigator.h"
#import "RDLDataSourceNavigator.h"
#import "RDLParameterInspectorView.h"
#import "RDLProblemsView.h"
#import "RDLParameterNavigator.h"
#import "RDLDataSourceView.h"
#import "RDLDatasetFieldsView.h"
#import "RDLInsertPalette.h"
#import "RDLPane.h"
#import "RDLFieldInspectorView.h"
#import "RDLPageGeometry.h"
#import "ThirdParty/DMTabBar/DMTabBar.h"
#import "ThirdParty/DMTabBar/DMTabBarItem.h"
#import <objc/runtime.h>
#import "RDLReportDesignerParts.h"

// The delegate methods the class says it answers are answered here.
#pragma clang diagnostic ignored "-Wobjc-protocol-method-implementation"

@implementation RDLReportDesigner (RDLPanes)

#pragma mark - Preview / export

- (void)showPreview:(id)sender {
  (void)sender;
  if (self.preview == nil)
    self.preview = [[RDLPreviewWindow alloc] initWithContext:self.context];
  [self.preview show];
}

// The bar draws icons rather than labels, so each pane gets a lettered badge
// and the pane name as its tool tip: the tab view's own items, as the XIB has
// them, label and all, so the bar cannot drift from the pages it chooses.
// Colours are the XForms Designer's, which group by role: blue-grey for what
// a thing is, blue for its contents, green for layout, orange for data.
static NSColor *RDLTabBadgeColor(NSString *identifier) {
  static NSDictionary<NSString *, NSArray<NSNumber *> *> *colors;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    colors = @{
      @"outline" : @[ @0.47, @0.53, @0.64 ],
      @"datasets" : @[ @0.70, @0.48, @0.32 ],
      @"insert" : @[ @0.32, @0.60, @0.53 ],
      @"problems" : @[ @0.72, @0.42, @0.40 ],
      @"report" : @[ @0.47, @0.53, @0.64 ],
      @"attributes" : @[ @0.36, @0.49, @0.72 ],
      @"style" : @[ @0.72, @0.52, @0.36 ],
    };
  });
  NSArray<NSNumber *> *rgb = colors[identifier] ?: colors[@"outline"];
  return [NSColor colorWithCalibratedRed:[rgb[0] doubleValue] green:[rgb[1] doubleValue] blue:[rgb[2] doubleValue] alpha:1];
}

void RDLFillTabBar(NSView *host, id target, SEL action, NSUInteger selected, NSTabView *pages) {
  DMTabBar *bar = (DMTabBar *)host;
  if (![bar isKindOfClass:[DMTabBar class]])
    return;
  NSMutableArray *items = [NSMutableArray array];
  NSUInteger tag = 0;
  for (NSTabViewItem *page in [pages tabViewItems]) {
    NSString *label = [page label] ?: @"";
    NSColor *color = RDLTabBadgeColor([[page identifier] description]);
    DMTabBarItem *item =
        [DMTabBarItem tabBarItemWithIcon:RDLTabBadge([label length] ? [[label substringToIndex:1] uppercaseString] : @"",
                                                     [color redComponent], [color greenComponent], [color blueComponent])
                                     tag:tag++];
    item.toolTip = label;
    [items addObject:item];
  }
  bar.tabBarItems = items;
  [bar setTarget:target action:action];
  bar.selectedIndex = selected;
}

// Selecting a bar item selects the tab of the same index. Nothing else: which
// pane is showing is not state worth keeping anywhere but in the tab view.
//
// The sender is the BAR, not the item: DMTabBar sends
// -performSelector:withObject:self, and its own comment says so. Reading a tag
// off it instead gives NSView's -1, which fails the bounds check below and
// silently selects nothing -- which is what both bars did.
static void RDLSelectTab(id sender, NSTabView *tabView) {
  if (![sender isKindOfClass:[DMTabBar class]])
    return;
  NSInteger i = (NSInteger)[(DMTabBar *)sender selectedIndex];
  if (i >= 0 && i < [tabView numberOfTabViewItems])
    [tabView selectTabViewItemAtIndex:i];
}

// The zoom the popup's titles name. Parsed from the title rather than kept in a
// parallel array: the two would drift, and the title is already the number.
static CGFloat RDLZoomFromTitle(NSString *title) {
  return [[title stringByReplacingOccurrencesOfString:@"%" withString:@""] doubleValue] / 100.0;
}

// The control lists what the keyboard steps through: one list, in
// RDLEditingContext, filled in here rather than written out in the XIB, where
// it would drift from the steps the moment either changed.
- (void)fillZoomControl {
  [self.zoomPop removeAllItems];
  for (NSNumber *stop in RDLZoomStops())
    [self.zoomPop addItemWithTitle:[NSString stringWithFormat:@"%g%%", [stop doubleValue] * 100]];
  [self syncZoomControl];
}

- (void)zoomChanged:(id)sender {
  RDL_UNUSED(sender);
  CGFloat zoom = RDLZoomFromTitle([self.zoomPop titleOfSelectedItem]);
  if (zoom > 0)
    self.context.zoom = zoom;
  [self updateRulers];
}

// The popup follows the context, so zooming from the menu or the keyboard
// shows there too. The nearest listed zoom wins when the context holds one the
// popup does not offer.
- (void)syncZoomControl {
  CGFloat zoom = self.context.zoom;
  NSInteger best = -1;
  CGFloat closest = CGFLOAT_MAX;
  for (NSInteger i = 0; i < [self.zoomPop numberOfItems]; i++) {
    CGFloat candidate = RDLZoomFromTitle([[self.zoomPop itemAtIndex:i] title]);
    if (fabs(candidate - zoom) < closest) {
      closest = fabs(candidate - zoom);
      best = i;
    }
  }
  if (best >= 0)
    [self.zoomPop selectItemAtIndex:best];
}

// Rulers come from NSScrollView, which both platforms implement, rather than
// being drawn here. The unit is the report's own -- inches -- and it has to be
// re-registered per zoom, because a ruler measures the document view's
// coordinates and one inch of paper is 72 points times the zoom. Zero is the
// paper's top-left, not the view's, so the numbers are the ones on the page.
- (void)updateRulers {
  CGFloat zoom = self.context.zoom > 0 ? self.context.zoom : 1.0;
  // The report's own unit, so the numbers beside the page are the ones the
  // author types into the inspector. Registered per unit as well as per zoom:
  // a name already registered keeps its old conversion factor.
  RDLReportUnit reportUnit = self.context.report.unit;
  NSString *abbr = RDLAbbreviationForReportUnit(reportUnit);
  BOOL metric = reportUnit == RDLReportUnitCentimeter;
  NSString *unit = [NSString stringWithFormat:@"RDL-%@@%.2f", abbr, zoom];
  // One of the report's units, in points: an inch is 72 of them, and a
  // centimetre is that divided by however many centimetres go to the inch.
  CGFloat pointsPerUnit = RDLPointsPerInch / (CGFloat)RDLUnitsFromInches(1.0, reportUnit);
  [NSRulerView registerUnitWithName:unit
                       abbreviation:abbr
       unitToPointsConversionFactor:pointsPerUnit * zoom
                        stepUpCycle:@[ metric ? @10 : @2 ]
                      stepDownCycle:@[ @0.5, @0.5 ]];
  NSPoint paper = [RDLPageGeometry defaultPaperOrigin];
  for (NSRulerView *ruler in @[ [self.canvasScroll horizontalRulerView] ?: (id)[NSNull null],
                                [self.canvasScroll verticalRulerView] ?: (id)[NSNull null] ]) {
    if (![ruler isKindOfClass:[NSRulerView class]])
      continue;
    [ruler setClientView:self.canvas];
    [ruler setMeasurementUnits:unit];
    [ruler setOriginOffset:[ruler orientation] == NSHorizontalRuler ? paper.x : paper.y];
  }
}

- (void)buildPanes {
  [self.canvasScroll setHasHorizontalRuler:YES];
  [self.canvasScroll setHasVerticalRuler:YES];
  [self.canvasScroll setRulersVisible:YES];
  [self updateRulers];
  [self syncZoomControl];

  // The Report and Style inspectors are built when they are first looked at:
  // see -reportInspector below.

  // How the tablix being worked in groups, under the canvas where the region
  // it is about is.
  self.groupsView = [[RDLGroupsView alloc] initWithFrame:[self.groupsHost bounds] context:self.context];
  RDLFillHost(self.groupsHost, self.groupsView);

  // What is wrong with the whole report, beside the ways into it.
  self.problemsView = [[RDLProblemsView alloc] initWithFrame:[self.problemsHost bounds] context:self.context];
  RDLFillHost(self.problemsHost, self.problemsView);

  self.datasetNavigator = [[RDLDatasetNavigator alloc] initWithFrame:[self.datasetNavigatorHost bounds]
                                                         context:self.context];
  self.datasetNavigator.delegate = self;
  RDLFillHost(self.datasetNavigatorHost, self.datasetNavigator);

  // The report's data sources, listed above its datasets, and the pane that
  // configures the one selected -- the centre, where whatever is being edited
  // goes.
  self.dataSourceNavigator = [[RDLDataSourceNavigator alloc]
      initWithFrame:[self.dataSourceNavigatorHost bounds] context:self.context];
  self.dataSourceNavigator.delegate = self;
  RDLFillHost(self.dataSourceNavigatorHost, self.dataSourceNavigator);
  self.dataSourceView = [[RDLDataSourceView alloc] initWithFrame:[self.dataSourceHost bounds]
                                                     context:self.context];
  RDLFillHost(self.dataSourceHost, self.dataSourceView);

  // Parameters: chosen in a list of their own, with their settings in the
  // inspector -- the same shape as a dataset's fields.
  self.parameterNavigator = [[RDLParameterNavigator alloc]
      initWithFrame:[self.parameterNavigatorHost bounds] context:self.context];
  self.parameterNavigator.delegate = self;
  RDLFillHost(self.parameterNavigatorHost, self.parameterNavigator);
  self.parameterInspector =
      [[RDLParameterInspectorView alloc] initWithFrame:[self.parameterInspectorHost bounds]
                                              context:self.context];
  RDLFillHost(self.parameterInspectorHost, self.parameterInspector);

  // The dataset's attributes table is what the centre shows when a dataset is
  // chosen, the way the Core Data builder shows an entity's attributes; the
  // data view is what it shows when none is. They are siblings in the tab's
  // view and only one of them is visible -- NOT one inside the other's scroll
  // view, which is where this began: a second subview of a clip view has no
  // background, so the data view drew through the attributes on top of it, and
  // scrolling the one underneath would have carried them along.
  NSScrollView *dataScroll = [self.dataView enclosingScrollView];
  self.datasetFields = [[RDLDatasetFieldsView alloc] initWithFrame:[dataScroll frame]
                                                       context:self.context];
  self.datasetFields.delegate = self;
  RDLFillHost([dataScroll superview], self.datasetFields);
  [self showDatasetFields:NO];

  // ... and the settings of whichever attribute is selected go where every
  // other selection's settings go.
  self.fieldInspector = [[RDLFieldInspectorView alloc] initWithFrame:[self.datasetInspectorHost bounds]
                                                         context:self.context];
  RDLFillHostScrolling(self.datasetInspectorHost, self.fieldInspector);

  self.palette = [[RDLInsertPalette alloc] initWithFrame:[self.paletteHost bounds] context:self.context];
  RDLFillHost(self.paletteHost, self.palette);

  self.sourceView = [[RDLSourceView alloc] initWithFrame:[self.sourceHost bounds] context:self.context];
  RDLFillHost(self.sourceHost, self.sourceView);
  self.sourceView.live = [self sourceIsVisible];
  [self reloadPanes];
}

- (void)reloadPanes {
  [self reloadBuiltInspectors];
  [self.datasetNavigator reload];
  [self.datasetFields reload];
  [self.dataSourceNavigator reload];
  [self.dataSourceView reload];
  [self.parameterNavigator reload];
  [self.parameterInspector showParameter:self.parameterInspector.parameter];
  [self.palette reload];
  // The source pane follows the report on its own, and writes it out only
  // when it is the pane being looked at. Serialising the whole report to
  // answer a change nobody can see is waste on any platform; on GNUstep it is
  // worse than waste, because building and discarding an NSXMLDocument
  // repeatedly damages the heap there -- see
  // Patches/gnustep-patch-repros/empty-loop.m, which kills a process in six
  // rounds with no RDLKit UI in it at all.
}

// Index 1 of the centre tabs is the source; 0 is the canvas and 2 the dataset.
- (BOOL)sourceIsVisible {
  return [self.centerTabView indexOfTabViewItem:[self.centerTabView selectedTabViewItem]] == 1;
}

// The centre's Dataset tab shows one of the two, never both.
- (void)showDatasetFields:(BOOL)show {
  [self.datasetFields setHidden:!show];
  [[self.dataView enclosingScrollView] setHidden:show];
}

// A parameter selected puts its settings in the inspector, where the settings
// of whatever is selected always go. It has no centre pane of its own: a
// parameter is a handful of properties, not a thing with contents.
- (void)parameterNavigator:(RDLParameterNavigator *)navigator
        didSelectParameter:(RDLParameter *)parameter {
  RDL_UNUSED(navigator);
  // The right pane follows from the selection, in -syncInspectorToSelection.
  [self.context.selection selectParameter:parameter];
}

// A data source selected shows it in the centre. It is the other thing in this
// report that is edited rather than drawn, and it comes first: a dataset reads
// from one.
- (void)dataSourceNavigator:(RDLDataSourceNavigator *)navigator
        didSelectDataSource:(RDLDataSource *)source {
  RDL_UNUSED(navigator);
  [self.context.selection selectDataSource:source];
}

// Adding a dataset when the report has no source to read from: the data-source
// navigator makes one and selects it, which also puts the person in the pane
// where its document is chosen.
- (void)datasetNavigatorNeedsDataSource:(RDLDatasetNavigator *)navigator {
  RDL_UNUSED(navigator);
  NSAlert *alert = [[NSAlert alloc] init];
  [alert setMessageText:@"Add a data source first"];
  [alert setInformativeText:@"A dataset is a query into a data source — a JSON, XML or "
                            @"delimited-text document — so this report needs one before it can "
                            @"have datasets."];
  [alert addButtonWithTitle:@"Add Data Source"];
  [alert addButtonWithTitle:@"Cancel"];
  if ([alert runModal] != NSAlertFirstButtonReturn)
    return;
  // Added and selected, which also puts the person in the pane where its
  // document is chosen.
  [self.dataSourceNavigator addDataSource:nil];
}

// A dataset selected shows it in the centre and puts its fields in the right
// pane; deselecting hands both back to the report and the selected element.
- (void)datasetNavigator:(RDLDatasetNavigator *)navigator
        didSelectDataSet:(RDLDataSet *)dataSet {
  RDL_UNUSED(navigator);
  [self.context.selection selectDataSet:dataSet];
}

// An attribute selected in the centre puts its settings in the inspector,
// which is the same swap an element makes.
- (void)datasetFieldsView:(RDLDatasetFieldsView *)view didSelectField:(RDLField *)field {
  // Say what is selected; the panes follow from that. Selecting one thing
  // unselects the others because the selection holds one at a time, not
  // because each pane remembers to put the others away.
  [self.context.selection selectDatasetField:field inDataSet:view.dataSet];
}

- (void)buildTabBars {
  // Both side panes are choosers. The centre is not: Preview or Source is a
  // segmented control, and the dataset pane arrives because a dataset was
  // selected rather than because a tab was clicked.
  RDLFillTabBar(self.leftTabBar, self, @selector(leftTabChanged:), 0, self.leftTabView);
  // Report first -- page size and margins, which belong to the document rather
  // than to anything in it -- then the attributes of whatever is selected.
  RDLFillTabBar(self.rightTabBar, self, @selector(rightTabChanged:), 1, self.rightTabView);
}

// The centre shows the report -- as a preview or as its source -- or a
// dataset. The first two are the user's choice; the third is a consequence of
// what is selected, so choosing Preview or Source also means "show the report
// again" when a dataset was showing.
- (void)centerModeChanged:(id)sender {
  RDL_UNUSED(sender);
  [self showCentreTab:[self.centerMode selectedSegment] == 1 ? 1 : 0];
}

// The one way the centre is switched, so the source pane always learns whether
// it is the pane being looked at -- which is when it writes the report out.
- (void)showCentreTab:(NSInteger)index {
  [self.centerTabView selectTabViewItemAtIndex:index];
  self.sourceView.live = [self sourceIsVisible];
}

- (void)showDatasetPane {
  [self showCentreTab:2];
}

- (void)rightTabChanged:(id)sender {
  RDLSelectTab(sender, self.rightTabView);
  [self buildRightTabPane];
}

// The right pane's three tabs are three inspectors, and the sections they are
// built from are the largest XIB in this application. Building all three when
// the window opens is three loads of it before anything is on screen -- on
// GNUstep, where a XIB is read from its XML every time rather than compiled,
// that is most of what made opening a report feel slow. Two of the three are
// behind tabs nobody has asked for yet, so they wait until they are.
- (void)buildRightTabPane {
  NSInteger index = [self.rightTabView indexOfTabViewItem:[self.rightTabView selectedTabViewItem]];
  if (index == 0)
    [self reportInspector];
  else if (index == 2)
    [self styleInspector];
}

// The Attributes tab is the one that swaps. Which inspector it holds is a
// function of what is selected, not something the user picks: an element
// selected means the element inspector, a dataset field means the field
// inspector. The tab itself stays where the user left it.
// The right pane is two tabs: the report itself, and the attributes of
// whatever is selected. Selecting something is asking to see its settings, so
// it brings the Attributes tab forward -- selecting a dataset and a parameter
// each used to do that for themselves, and an element did not, so clicking a
// tablix while the Report tab was showing appeared to do nothing at all.
//
// Selecting the report is the exception: its settings are what the Report tab
// shows, so there is nothing to bring forward.
- (void)showAttributesForSelection {
  if (self.context.selection.scope == RDLSelectionScopeReport)
    return;
  // Hosted, the inspectors are the host's tabs, and it is asked; it leaves the
  // Style tab in front, which shows the selection too.
  if (_hosted) {
    id<RDLReportDesignerDelegate> delegate = self.delegate;
    if ([_inspectorControllers count] > 1 && [delegate respondsToSelector:@selector(reportDesigner:showPart:)])
      [delegate reportDesigner:self showPart:_inspectorControllers[1]];
    return;
  }
  // The Style tab shows the selection too, so there is nothing to bring
  // forward when that is the tab being worked in.
  if ([self.rightTabView indexOfTabViewItem:[self.rightTabView selectedTabViewItem]] == 2)
    return;
  [self.rightTabView selectTabViewItemAtIndex:1];
  [self.rightTabBar setValue:@1 forKey:@"selectedIndex"];
}

- (void)syncInspectorToSelection {
  // One question asked once: what is selected? Each pane then shows that or
  // nothing. Nothing here decides precedence, because there is none to decide
  // -- the selection holds one thing, and choosing another replaced it.
  RDLSelection *selection = self.context.selection;
  [self showAttributesForSelection];
  RDLField *field = selection.scope == RDLSelectionScopeDatasetField ? selection.datasetField : nil;
  RDLParameter *parameter =
      selection.scope == RDLSelectionScopeParameter ? selection.parameter : nil;

  [self.fieldInspector showField:field ofDataSet:selection.dataSet];
  [self.parameterInspector showParameter:parameter];
  // Emptied is not enough on GNUstep, where a pane the tab view is not showing
  // can still draw over the one it is; hidden as well, so only one is ever on
  // screen.
  [self.fieldInspector setHidden:field == nil];
  [self.parameterInspector setHidden:parameter == nil];
  NSInteger which = field != nil ? 1 : (parameter != nil ? 2 : 0);
  [self.attributeTabView selectTabViewItemAtIndex:which];
}

- (void)leftTabChanged:(id)sender {
  RDLSelectTab(sender, self.leftTabView);
}

- (void)toggleDesignPreview:(id)sender {
  [self showPreview:sender];
}

- (void)exportPDF:(id)sender {
  RDL_UNUSED(sender);
  [self exportUsingBackend:[self.context.document exportBackendForPathExtension:@"pdf"]];
}

// One path for every backend the kit offers; the panel's chosen extension
// picks which, so adding a backend needs no change here.
- (void)exportUsingBackend:(id<RDLBackend>)backend {
  RDLDocument *doc = self.context.document;
  if (backend == nil)
    return;
  NSMutableArray *types = [NSMutableArray array];
  for (id<RDLBackend> b in [doc exportBackends])
    [types addObject:b.pathExtension];
  NSSavePanel *p = [NSSavePanel savePanel];
  [p setAllowedFileTypes:types];
  [p setNameFieldStringValue:[doc suggestedFileNameForBackend:backend]];
  if ([p runModal] != NSOKButton)
    return;
  NSURL *url = [p URL];
  // Honour the extension the user actually chose.
  id<RDLBackend> chosen =
      [doc exportBackendForPathExtension:[url pathExtension]] ?: backend;
  NSError *err = nil;
  if (![doc exportUsingBackend:chosen toURL:url error:&err]) {
    NSAlert *a = [[NSAlert alloc] init];
    [a setMessageText:@"Could not export"];
    [a setInformativeText:err.localizedDescription ?: @""];
    [a runModal];
  }
}

@end
