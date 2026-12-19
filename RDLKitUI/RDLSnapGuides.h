/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>

// Exported where RDLKitUI is built for Windows, imported elsewhere.
#ifndef RDLKITUI_EXPORT
#define RDLKITUI_EXPORT FOUNDATION_EXPORT
#endif

// Smart-guide snapping as plain rect geometry, checkable without a canvas.
@interface RDLSnapResult : NSObject
// The input rect when nothing was close enough.
@property (nonatomic, readonly, assign) NSRect rect;
// Each a rect one unit thick.
@property (nonatomic, readonly, copy) NSArray<NSValue *> *guides;
@property (nonatomic, readonly, assign) BOOL snapped;
@end

// Edges and middles on each axis, nearest within `tolerance`; keeps the size.
RDLKITUI_EXPORT RDLSnapResult *RDLSnapMovedRect(NSRect rect, NSArray<NSValue *> *others,
                                                  CGFloat tolerance);

// Only the edges `kind` moves may snap, to neighbours' edges, widths or heights.
RDLKITUI_EXPORT RDLSnapResult *RDLSnapSizedRect(NSRect rect, NSString *kind,
                                                  NSArray<NSValue *> *others, CGFloat tolerance);
