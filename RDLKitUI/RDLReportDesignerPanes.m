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

#pragma clang diagnostic ignored "-Wobjc-protocol-method-implementation"

@implementation RDLReportDesigner (RDLPanes)

#pragma mark - Preview / export

- (void)showPreview:(id)sender {
  (void)sender;
  if (self.preview == nil)
    self.preview = [[RDLPreviewWindow alloc] initWithContext:self.context];
  [self.preview show];
}

// The bar draws icons, so each pane gets a lettered badge coloured by role (the XForms Designer's colours).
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

// The sender is the bar, not the item: DMTabBar sends -performSelector:withObject:self.
static void RDLSelectTab(id sender, NSTabView *tabView) {
  if (![sender isKindOfClass:[DMTabBar class]])
    return;
  NSInteger i = (NSInteger)[(DMTabBar *)sender selectedIndex];
  if (i >= 0 && i < [tabView numberOfTabViewItems])
    [tabView selectTabViewItemAtIndex:i];
}

// Parsed from the title rather than a parallel array that could drift.
static CGFloat RDLZoomFromTitle(NSString *title) {
  return [[title stringByReplacingOccurrencesOfString:@"%" withString:@""] doubleValue] / 100.0;
}

// Filled from RDLEditingContext's zoom steps rather than the XIB, so the two can't drift.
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

// The nearest listed zoom wins when the context holds one the popup does not offer.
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

// Re-registered per zoom: a ruler measures the document view's coordinates. Zero is the paper's top-left.
- (void)updateRulers {
  CGFloat zoom = self.context.zoom > 0 ? self.context.zoom : 1.0;
  // Registered per unit too: a name already registered keeps its old conversion factor.
  RDLReportUnit reportUnit = self.context.report.unit;
  NSString *abbr = RDLAbbreviationForReportUnit(reportUnit);
  BOOL metric = reportUnit == RDLReportUnitCentimeter;
  NSString *unit = [NSString stringWithFormat:@"RDL-%@@%.2f", abbr, zoom];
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

  self.groupsView = [[RDLGroupsView alloc] initWithFrame:[self.groupsHost bounds] context:self.context];
  RDLFillHost(self.groupsHost, self.groupsView);

  self.parameterPane = [[RDLParameterLayoutPane alloc] initWithFrame:[self.parameterPaneHost bounds]
                                                             context:self.context];
  RDLFillHost(self.parameterPaneHost, self.parameterPane);
  [self fitParametersPane];

  self.problemsView = [[RDLProblemsView alloc] initWithFrame:[self.problemsHost bounds] context:self.context];
  RDLFillHost(self.problemsHost, self.problemsView);

  self.datasetNavigator = [[RDLDatasetNavigator alloc] initWithFrame:[self.datasetNavigatorHost bounds]
                                                         context:self.context];
  self.datasetNavigator.delegate = self;
  RDLFillHost(self.datasetNavigatorHost, self.datasetNavigator);

  self.dataSourceNavigator = [[RDLDataSourceNavigator alloc]
      initWithFrame:[self.dataSourceNavigatorHost bounds] context:self.context];
  self.dataSourceNavigator.delegate = self;
  RDLFillHost(self.dataSourceNavigatorHost, self.dataSourceNavigator);
  self.dataSourceView = [[RDLDataSourceView alloc] initWithFrame:[self.dataSourceHost bounds]
                                                     context:self.context];
  RDLFillHost(self.dataSourceHost, self.dataSourceView);

  self.parameterNavigator = [[RDLParameterNavigator alloc]
      initWithFrame:[self.parameterNavigatorHost bounds] context:self.context];
  self.parameterNavigator.delegate = self;
  RDLFillHost(self.parameterNavigatorHost, self.parameterNavigator);
  self.parameterInspector =
      [[RDLParameterInspectorView alloc] initWithFrame:[self.parameterInspectorHost bounds]
                                              context:self.context];
  RDLFillHost(self.parameterInspectorHost, self.parameterInspector);

  // Siblings, not one inside the other's scroll view: a clip view's second subview has no background and draws through.
  NSScrollView *dataScroll = [self.dataView enclosingScrollView];
  self.datasetFields = [[RDLDatasetFieldsView alloc] initWithFrame:[dataScroll frame]
                                                       context:self.context];
  self.datasetFields.delegate = self;
  RDLFillHost([dataScroll superview], self.datasetFields);
  [self showDatasetFields:NO];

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
  // Written out only when visible: on GNUstep repeatedly building NSXMLDocuments damages the heap (Patches/gnustep-patch-repros/empty-loop.m).
}

// Index 1 of the centre tabs is the source; 0 is the canvas and 2 the dataset.
- (BOOL)sourceIsVisible {
  return [self.centerTabView indexOfTabViewItem:[self.centerTabView selectedTabViewItem]] == 1;
}

- (void)showDatasetFields:(BOOL)show {
  [self.datasetFields setHidden:!show];
  [[self.dataView enclosingScrollView] setHidden:show];
}

- (void)parameterNavigator:(RDLParameterNavigator *)navigator
        didSelectParameter:(RDLParameter *)parameter {
  RDL_UNUSED(navigator);
  [self.context.selection selectParameter:parameter];
}

- (void)dataSourceNavigator:(RDLDataSourceNavigator *)navigator
        didSelectDataSource:(RDLDataSource *)source {
  RDL_UNUSED(navigator);
  [self.context.selection selectDataSource:source];
}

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
  [self.dataSourceNavigator addDataSource:nil];
}

- (void)datasetNavigator:(RDLDatasetNavigator *)navigator
        didSelectDataSet:(RDLDataSet *)dataSet {
  RDL_UNUSED(navigator);
  [self.context.selection selectDataSet:dataSet];
}

- (void)datasetFieldsView:(RDLDatasetFieldsView *)view didSelectField:(RDLField *)field {
  [self.context.selection selectDatasetField:field inDataSet:view.dataSet];
}

- (void)buildTabBars {
  RDLFillTabBar(self.leftTabBar, self, @selector(leftTabChanged:), 0, self.leftTabView);
  RDLFillTabBar(self.rightTabBar, self, @selector(rightTabChanged:), 1, self.rightTabView);
}

// Choosing Preview or Source also means "show the report again" when a dataset was showing.
- (void)centerModeChanged:(id)sender {
  RDL_UNUSED(sender);
  [self showCentreTab:[self.centerMode selectedSegment] == 1 ? 1 : 0];
}

// The one way the centre is switched, so the source pane knows when it is visible.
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

// Built lazily: the inspector XIB is large, and GNUstep parses XIB XML on every load.
- (void)buildRightTabPane {
  NSInteger index = [self.rightTabView indexOfTabViewItem:[self.rightTabView selectedTabViewItem]];
  if (index == 0)
    [self reportInspector];
  else if (index == 2)
    [self styleInspector];
}

// Selecting something brings the Attributes tab forward, unless it is the report, which the Report tab shows.
- (void)showAttributesForSelection {
  if (self.context.selection.scope == RDLSelectionScopeReport)
    return;
  // Hosted, the inspectors are the host's tabs.
  if (_hosted) {
    id<RDLReportDesignerDelegate> delegate = self.delegate;
    if ([_inspectorControllers count] > 1 && [delegate respondsToSelector:@selector(reportDesigner:showPart:)])
      [delegate reportDesigner:self showPart:_inspectorControllers[1]];
    return;
  }
  // The Style tab shows the selection too.
  if ([self.rightTabView indexOfTabViewItem:[self.rightTabView selectedTabViewItem]] == 2)
    return;
  [self.rightTabView selectTabViewItemAtIndex:1];
  [self.rightTabBar setValue:@1 forKey:@"selectedIndex"];
}

- (void)syncInspectorToSelection {
  RDLSelection *selection = self.context.selection;
  [self showAttributesForSelection];
  RDLField *field = selection.scope == RDLSelectionScopeDatasetField ? selection.datasetField : nil;
  RDLParameter *parameter =
      selection.scope == RDLSelectionScopeParameter ? selection.parameter : nil;

  [self.fieldInspector showField:field ofDataSet:selection.dataSet];
  [self.parameterInspector showParameter:parameter];
  // Hidden as well as emptied: on GNUstep an unshown tab's pane can still draw over the shown one.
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

// The panel's chosen extension picks the backend.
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
