/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// The old "designer window" name for RDLReportDesignerWindowController, kept for RDLDesigner and its checks.
#import "RDLReportDesignerWindowController.h"
#import "RDLReportDesignerInternal.h"

@class RDLEditingContext;

@compatibility_alias RDLDesignerWindow RDLReportDesignerWindowController;

@interface RDLReportDesignerWindowController ()
// What -[RDLDocument makeWindowControllers] builds.
- (instancetype)initWithContext:(RDLEditingContext *)context;
@property (nonatomic, readonly, strong) RDLEditingContext *context;
@end

// Forwarded to the hosted designer.
@interface RDLReportDesignerWindowController (RDLDesignerForwarding) <RDLDataSourceNavigatorDelegate,
    RDLDatasetNavigatorDelegate, RDLParameterNavigatorDelegate, RDLDatasetFieldsViewDelegate>
+ (NSString *)openingNotesForReport:(RDLReport *)report;
- (void)showPreview:(id)sender;
- (void)toggleDesignPreview:(id)sender;
- (void)exportPDF:(id)sender;
- (void)leftTabChanged:(id)sender;
- (void)rightTabChanged:(id)sender;
- (void)zoomChanged:(id)sender;
- (void)syncZoomControl;
- (void)centerModeChanged:(id)sender;
- (void)syncInspectorToSelection;
- (void)addElement:(id)sender;
- (BOOL)loadAddElementPanel;
- (void)layOutAddElementPanelForKinds:(NSArray<NSNumber *> *)kinds;
- (void)removeElement:(id)sender;
- (void)editSubreport:(id)sender;
- (NSURL *)URLForSubreport:(RDLSubreport *)subreport;
- (void)toggleGroupsPane:(id)sender;
- (BOOL)groupsPaneIsShowing;
- (void)toggleParametersPane:(id)sender;
- (BOOL)parametersPaneIsShowing;
- (void)presentOpeningNotes;
@end
