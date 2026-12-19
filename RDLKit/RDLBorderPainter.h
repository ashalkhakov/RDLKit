/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// Draws an RDL border for the preview, the PDF and the designer canvas alike.
#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>

@class RDLStyle;

@interface RDLBorderPainter : NSObject

// `scale` multiplies each edge's width (the canvas's zoom, else 1); `rect` is in a flipped view.
+ (void)drawBorderOfStyle:(RDLStyle *)style inRect:(NSRect)rect scale:(CGFloat)scale;

// The background colour only, nothing when transparent; gradients and images are the preview's.
+ (void)fillBackgroundOfStyle:(RDLStyle *)style inRect:(NSRect)rect;

@end
