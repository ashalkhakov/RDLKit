/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>

// Exported where RDLKitUI is built for Windows, imported elsewhere.
#ifndef RDLKITUI_EXPORT
#define RDLKITUI_EXPORT FOUNDATION_EXPORT
#endif

@class RDLEditingContext;

// Carries the expression to bind and the label to name the textbox after.
RDLKITUI_EXPORT NSString * const RDLPaletteDragType;
RDLKITUI_EXPORT NSString * const RDLPaletteExpressionKey;
RDLKITUI_EXPORT NSString * const RDLPaletteLabelKey;

// Report Builder's palette: drag a parameter, field or global to make a bound textbox.
@interface RDLInsertPalette : NSView
- (instancetype)initWithFrame:(NSRect)frame context:(RDLEditingContext *)context;
- (void)reload;
// Exposed for checks.
@property (nonatomic, readonly, copy) NSArray<NSDictionary *> *rows;
@end
