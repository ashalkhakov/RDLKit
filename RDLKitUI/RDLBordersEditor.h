/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import "RDLKit.h"

@class RDLEditingContext;

// Modal panel for an item's default and four edge borders; a blank edge inherits the default, unlike None.
@interface RDLBordersEditor : NSObject

// YES when accepted.
+ (BOOL)runForItem:(RDLItem *)item context:(RDLEditingContext *)context;

// Built but not shown, for checks. nil for an item not in this report.
+ (instancetype)editorForItem:(RDLItem *)item context:(RDLEditingContext *)context;

// Edits a blank text box, put in the cell only if OK changed something. nil unless an empty cell is selected.
+ (BOOL)runForSelectedEmptyCellInContext:(RDLEditingContext *)context;
+ (instancetype)editorForSelectedEmptyCellInContext:(RDLEditingContext *)context;

// RDLBoxEdgeUnspecified is the default border. Never nil: an empty border means "states nothing", not None.
- (RDLBorder *)borderForEdge:(RDLBoxEdge)edge;

// One undo step; nothing recorded when nothing changed (still YES). Empty edges are removed.
- (BOOL)apply;

- (void)colorWellPicked:(id)sender;
@end
