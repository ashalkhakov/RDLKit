/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// What RDLReportDesigner's files share with each other and no one else.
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

// How narrow a side pane may be dragged. Named because two delegate methods
// have to agree on it.
static const CGFloat kRDLSidePaneMinimum = 160.0;

// The centre, top and bottom: what the canvas keeps for the page, how tall the
// groups pane opens, and the least it can be dragged to before it shuts.
static const CGFloat kRDLCanvasMinimumHeight = 200.0;

static const CGFloat kRDLGroupsPaneHeight = 140.0;

// What the pane needs to be any use: its heading, a row or two of the tree,
// and the row of buttons under it. Less than this and the buttons are the part
// that goes, which is the pane's only way of doing anything.
static const CGFloat kRDLGroupsPaneMinimum = 96.0;

// What the two side panes open at. The right one has to clear the inspector's
// sections, which are 260 points wide with a scroller beside them.
static const CGFloat kRDLLeftPaneWidth = 220.0;

static const CGFloat kRDLRightPaneWidth = 300.0;

@interface RDLReportDesigner () <RDLDatasetFieldsViewDelegate, RDLDataSourceNavigatorDelegate,
                                 NSSplitViewDelegate>
// RDLReportDesigner.xib. The three panes of the split, which are also the
// parts a host may take (-navigatorPane, -editorPane, -inspectorPane).
@property (nonatomic, strong) IBOutlet NSView *leftPane, *centerPane, *rightPane;
// The Preview and PDF buttons above the split.
@property (nonatomic, strong) IBOutlet NSButton *previewButton, *pdfButton;
@property (nonatomic, strong) IBOutlet NSSplitView *split;
// The centre's own split: the canvas, and the groups pane under it, which
// collapses.
@property (nonatomic, strong) IBOutlet NSSplitView *centerSplit;
@property (nonatomic, strong) IBOutlet RDLCanvasView *canvas;
@property (nonatomic, strong) IBOutlet NSScrollView *canvasScroll;
@property (nonatomic, strong) IBOutlet NSOutlineView *outline;
@property (nonatomic, strong) IBOutlet RDLInspectorView *inspector;
@property (nonatomic, strong) IBOutlet NSScrollView *inspectorScroll;
@property (nonatomic, strong) IBOutlet RDLDataView *dataView;
// Each pane is a segmented control over a tabless tab view: the control is the
// visible chrome, the tab view holds the panes. Hosts are empty views the
// later stages fill; they carry a label so an empty pane says what belongs
// there rather than looking broken.
@property (nonatomic, strong) IBOutlet NSView *leftTabBar, *rightTabBar;
@property (nonatomic, strong) IBOutlet NSSegmentedControl *centerMode;
@property (nonatomic, strong) IBOutlet NSPopUpButton *zoomPop;
@property (nonatomic, strong) IBOutlet NSTabView *leftTabView, *centerTabView, *rightTabView;
// Inside the right pane's Attributes tab: the element inspector or the dataset
// field inspector, whichever the selection calls for.
@property (nonatomic, strong) IBOutlet NSTabView *attributeTabView;
// Built into the XIB's empty hosts: a host is a place in the layout, and what
// goes in it is decided here.
@property (nonatomic, strong) RDLInspectorView *reportInspector;
@property (nonatomic, strong) RDLDatasetNavigator *datasetNavigator;
@property (nonatomic, strong) RDLDataSourceNavigator *dataSourceNavigator;
@property (nonatomic, strong) RDLDataSourceView *dataSourceView;
@property (nonatomic, strong) RDLParameterNavigator *parameterNavigator;
@property (nonatomic, strong) RDLParameterInspectorView *parameterInspector;
@property (nonatomic, strong) RDLDatasetFieldsView *datasetFields;
// The centre's Dataset tab shows the dataset being edited or the data view.
- (void)showDatasetFields:(BOOL)show;
@property (nonatomic, strong) RDLInsertPalette *palette;
@property (nonatomic, strong) RDLFieldInspectorView *fieldInspector;
@property (nonatomic, strong) IBOutlet NSView *datasetNavigatorHost, *sourceHost, *paletteHost;
// The report as RDL, and the way back: what is typed there becomes the report.
@property (nonatomic, strong) RDLSourceView *sourceView;
@property (nonatomic, strong) IBOutlet NSView *problemsHost, *groupsHost;
@property (nonatomic, strong) IBOutlet NSView *styleInspectorHost;
// How what is selected looks, in a tab of its own.
@property (nonatomic, strong) RDLInspectorView *styleInspector;
// How the region being worked in groups, under the canvas.
@property (nonatomic, strong) RDLGroupsView *groupsView;
// What is wrong with the report, listed beside the ways into it.
@property (nonatomic, strong) RDLProblemsView *problemsView;
// Data sources sit above the datasets, which is the order they are made in: a
// source says where data comes from, and a dataset then names one.
@property (nonatomic, strong) IBOutlet NSView *dataSourceNavigatorHost, *dataSourceHost;
// And the parameters: the third thing a report defines rather than draws.
@property (nonatomic, strong) IBOutlet NSView *parameterNavigatorHost, *parameterInspectorHost;
@property (nonatomic, strong) IBOutlet NSView *reportInspectorHost, *datasetInspectorHost;
@property (nonatomic, strong) RDLOutlineDataSource *outlineSource;
// The report as it comes out, in a window of its own.
@property (nonatomic, strong) RDLPreviewWindow *preview;
// RDLAddElementPanel.xib -- reloaded per use, since its height depends on how
// many element kinds the selection allows.
@property (nonatomic, strong) IBOutlet NSWindow *palettePanel;
@property (nonatomic, strong) IBOutlet NSTextField *paletteInfoLabel;
@property (nonatomic, strong) IBOutlet NSButton *paletteCancelButton;
// Each kind's button is a copy of this one.
@property (nonatomic, strong) IBOutlet NSButton *paletteKindButtonPrototype;
@end

@interface RDLReportDesigner () {
@package
  // How tall the groups pane was when it was last shut, so it comes back that
  // size.
  CGFloat _groupsPaneHeight;
  BOOL _presentedOpeningNotes;
  RDLExpressionFieldEditor *_fieldEditor;
  BOOL _embedsSidePanes, _embedsGroupsPane;
  BOOL _wasDirty;
  // Spread over a host's window (-setHosted:), and the parts handed to it.
  BOOL _hosted;
  NSArray<NSViewController *> *_inspectorControllers;
  NSViewController *_insertController, *_groupsController;
}
@end

void RDLFillTabBar(NSView *host, id target, SEL action, NSUInteger selected, NSTabView *pages);

// What one of its files calls in another.
@interface RDLReportDesigner (RDLParts)
- (void)reloadBuiltInspectors;
- (void)setGroupsPaneHeight:(CGFloat)wanted;
- (void)fillZoomControl;
- (void)updateRulers;
- (void)buildPanes;
- (void)reloadPanes;
- (void)buildTabBars;
- (void)showCentreTab:(NSInteger)index;
- (void)exportUsingBackend:(id<RDLBackend>)backend;
@end
