/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>

@class RDLDocument;

// A control per asked parameter with its problem beside it; used in the data pane and the preview's bar.
@interface RDLParameterPrompts : NSView
- (instancetype)initWithFrame:(NSRect)frame document:(RDLDocument *)document;
@property (nonatomic, strong) RDLDocument *document;
// Returns the height it sized itself to.
- (CGFloat)reload;
// YES: in the report's parameter layout's cells, as ReportViewer's pane. NO (default): one column in report order.
@property (nonatomic, assign) BOOL followsLayout;
// Nothing is built when zero; the owner says so in its own words.
@property (nonatomic, readonly) NSUInteger askedCount;
// The owner rebuilds, as it usually has more to redo than this view.
@property (nonatomic, copy) void (^whenValueGiven)(void);
// An owner observing the document checks this before rebuilding, or it tears down the control in use.
@property (nonatomic, readonly) BOOL applying;
// Declared for checks.
- (void)paramChanged:(NSControl *)sender;
- (void)severalValuesChanged:(id)sender;
@end
