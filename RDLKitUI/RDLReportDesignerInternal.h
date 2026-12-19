/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// For the window controller, the RDLDesigner app and the checks; hosts don't need it.
#import "RDLReportDesigner.h"
#import "RDLReportDesignerWindowController.h"

#import "RDLDataSourceNavigator.h"
#import "RDLParameterNavigator.h"
#import "RDLDatasetNavigator.h"
#import "RDLDatasetFieldsView.h"

// Exported when RDLKitUI is built for Windows, imported elsewhere.
#ifndef RDLKITUI_EXPORT
#define RDLKITUI_EXPORT FOUNDATION_EXPORT
#endif

@class RDLEditingContext;
@class RDLSubreport;

// With all three panes showing; smaller, the split collapses a pane.
RDLKITUI_EXPORT NSSize RDLReportDesignerMinimumSize(void);

@interface RDLReportDesignerCommand ()
- (instancetype)initWithGroup:(NSString *)group
                        title:(NSString *)title
                       action:(SEL)action
                keyEquivalent:(NSString *)keyEquivalent
                 modifierMask:(NSUInteger)modifierMask;
@end

@interface RDLReportDesigner () <RDLDataSourceNavigatorDelegate, RDLDatasetNavigatorDelegate,
                                 RDLParameterNavigatorDelegate, RDLDatasetFieldsViewDelegate>
@property (nonatomic, readonly, strong) RDLEditingContext *context;
- (instancetype)initWithContext:(RDLEditingContext *)context;
+ (BOOL)performsCommand:(SEL)action;
- (void)designerViewDidMoveToWindow;
- (void)presentOpeningNotes;
- (void)setDefaultPaneWidths;
- (void)toggleDesignPreview:(id)sender;
- (void)leftTabChanged:(id)sender;
- (void)rightTabChanged:(id)sender;
- (void)zoomChanged:(id)sender;
- (void)syncZoomControl;
- (void)centerModeChanged:(id)sender;
- (void)syncInspectorToSelection;
// Exposed so a check can drive what the modal panel lays out.
- (BOOL)loadAddElementPanel;
- (void)layOutAddElementPanelForKinds:(NSArray<NSNumber *> *)kinds;
// nil when the report has no folder to resolve against yet.
- (NSURL *)URLForSubreport:(RDLSubreport *)subreport;
- (BOOL)groupsPaneIsShowing;
- (BOOL)parametersPaneIsShowing;
@end

@interface RDLDesignerRootView : NSView
@property (nonatomic, weak) RDLReportDesigner *controller;
@end
