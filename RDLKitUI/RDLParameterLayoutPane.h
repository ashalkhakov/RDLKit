/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>

@class RDLEditingContext, RDLParameterGridView;

// Report Builder's Parameters pane above the design surface: the prompt grid, arranged through RDLEditor.
@interface RDLParameterLayoutPane : NSView
- (instancetype)initWithFrame:(NSRect)frame context:(RDLEditingContext *)context;
@property (nonatomic, strong) RDLEditingContext *context;
@property (nonatomic, readonly, strong) RDLParameterGridView *grid;
- (void)reload;
// The heading and every row.
- (CGFloat)fittingHeight;

// On the selected cell, from its context menu.
- (void)addParameter:(id)sender;
- (void)deleteParameter:(id)sender;
- (void)editParameter:(id)sender;
- (void)insertColumnLeft:(id)sender;
- (void)insertColumnRight:(id)sender;
- (void)insertRowAbove:(id)sender;
- (void)insertRowBelow:(id)sender;
- (void)deleteColumn:(id)sender;
- (void)deleteRow:(id)sender;
@end
