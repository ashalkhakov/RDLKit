/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// What RDLReportDesigner's files share with each other and no one else.
#import "RDLReportDesigner.h"
#import "RDLReportDesignerInternal.h"
#import "RDLKitUIBundle.h"
#import "RDLChange.h"
#import "RDLSelection.h"
#import "RDLPreviewWindow.h"
#import "RDLGroupsView.h"
#import "RDLParameterLayoutPane.h"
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

static const CGFloat kRDLSidePaneMinimum = 160.0;

static const CGFloat kRDLCanvasMinimumHeight = 200.0;

static const CGFloat kRDLGroupsPaneHeight = 140.0;

// Less than this and the buttons, the pane's only commands, are cut off.
static const CGFloat kRDLGroupsPaneMinimum = 96.0;

// Past this the Parameters pane scrolls rather than taking more of the canvas.
static const CGFloat kRDLParametersPaneMaximum = 150.0;

// The right pane must clear the inspector's 260-point sections plus a scroller.
static const CGFloat kRDLLeftPaneWidth = 220.0;

static const CGFloat kRDLRightPaneWidth = 300.0;

@interface RDLReportDesigner () <RDLDatasetFieldsViewDelegate, RDLDataSourceNavigatorDelegate,
                                 NSSplitViewDelegate>
// Also the parts a host may take (-navigatorPane, -editorPane, -inspectorPane).
@property (nonatomic, strong) IBOutlet NSView *leftPane, *centerPane, *rightPane;
@property (nonatomic, strong) IBOutlet NSButton *previewButton, *pdfButton;
@property (nonatomic, strong) IBOutlet NSSplitView *split;
@property (nonatomic, strong) IBOutlet NSSplitView *centerSplit;
@property (nonatomic, strong) IBOutlet RDLCanvasView *canvas;
@property (nonatomic, strong) IBOutlet NSScrollView *canvasScroll;
@property (nonatomic, strong) IBOutlet NSOutlineView *outline;
@property (nonatomic, strong) IBOutlet RDLInspectorView *inspector;
@property (nonatomic, strong) IBOutlet NSScrollView *inspectorScroll;
@property (nonatomic, strong) IBOutlet RDLDataView *dataView;
@property (nonatomic, strong) IBOutlet NSView *leftTabBar, *rightTabBar;
@property (nonatomic, strong) IBOutlet NSSegmentedControl *centerMode;
@property (nonatomic, strong) IBOutlet NSPopUpButton *zoomPop;
@property (nonatomic, strong) IBOutlet NSTabView *leftTabView, *centerTabView, *rightTabView;
@property (nonatomic, strong) IBOutlet NSTabView *attributeTabView;
@property (nonatomic, strong) RDLInspectorView *reportInspector;
@property (nonatomic, strong) RDLDatasetNavigator *datasetNavigator;
@property (nonatomic, strong) RDLDataSourceNavigator *dataSourceNavigator;
@property (nonatomic, strong) RDLDataSourceView *dataSourceView;
@property (nonatomic, strong) RDLParameterNavigator *parameterNavigator;
@property (nonatomic, strong) RDLParameterInspectorView *parameterInspector;
@property (nonatomic, strong) RDLDatasetFieldsView *datasetFields;
- (void)showDatasetFields:(BOOL)show;
@property (nonatomic, strong) RDLInsertPalette *palette;
@property (nonatomic, strong) RDLFieldInspectorView *fieldInspector;
@property (nonatomic, strong) IBOutlet NSView *datasetNavigatorHost, *sourceHost, *paletteHost;
// What is typed there becomes the report.
@property (nonatomic, strong) RDLSourceView *sourceView;
@property (nonatomic, strong) IBOutlet NSView *problemsHost, *groupsHost;
@property (nonatomic, strong) IBOutlet NSView *styleInspectorHost;
@property (nonatomic, strong) RDLInspectorView *styleInspector;
@property (nonatomic, strong) RDLGroupsView *groupsView;
// The centre split's top pane: the Parameters pane over the canvas.
@property (nonatomic, strong) IBOutlet NSView *canvasArea, *parameterPaneHost;
@property (nonatomic, strong) RDLParameterLayoutPane *parameterPane;
@property (nonatomic, strong) RDLProblemsView *problemsView;
@property (nonatomic, strong) IBOutlet NSView *dataSourceNavigatorHost, *dataSourceHost;
@property (nonatomic, strong) IBOutlet NSView *parameterNavigatorHost, *parameterInspectorHost;
@property (nonatomic, strong) IBOutlet NSView *reportInspectorHost, *datasetInspectorHost;
@property (nonatomic, strong) RDLOutlineDataSource *outlineSource;
@property (nonatomic, strong) RDLPreviewWindow *preview;
// Reloaded per use: its height depends on how many element kinds the selection allows.
@property (nonatomic, strong) IBOutlet NSWindow *palettePanel;
@property (nonatomic, strong) IBOutlet NSTextField *paletteInfoLabel;
@property (nonatomic, strong) IBOutlet NSButton *paletteCancelButton;
@property (nonatomic, strong) IBOutlet NSButton *paletteKindButtonPrototype;
@end

@interface RDLReportDesigner () {
@package
  // So it reopens at the size it was shut at.
  CGFloat _groupsPaneHeight;
  BOOL _presentedOpeningNotes;
  RDLExpressionFieldEditor *_fieldEditor;
  BOOL _embedsSidePanes, _embedsGroupsPane;
  BOOL _hidesParametersPane;
  BOOL _wasDirty;
  BOOL _hosted;
  NSArray<NSViewController *> *_inspectorControllers;
  NSViewController *_insertController, *_groupsController;
}
@end

void RDLFillTabBar(NSView *host, id target, SEL action, NSUInteger selected, NSTabView *pages);

@interface RDLReportDesigner (RDLParts)
- (void)reloadBuiltInspectors;
- (void)setGroupsPaneHeight:(CGFloat)wanted;
// Sized to its rows, or shut; the canvas takes the rest.
- (void)fitParametersPane;
- (void)fillZoomControl;
- (void)updateRulers;
- (void)buildPanes;
- (void)reloadPanes;
- (void)buildTabBars;
- (void)showCentreTab:(NSInteger)index;
- (void)exportUsingBackend:(id<RDLBackend>)backend;
@end
