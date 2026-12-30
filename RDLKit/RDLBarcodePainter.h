/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// Fills a code's dark modules.
#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>

@interface RDLBarcodePainter : NSObject
// Each rect scaled and moved to `corner`; filled as one shape, so that no hairline shows between two that touch.
+ (void)fillRects:(NSArray<NSValue *> *)rects scale:(CGFloat)scale at:(NSPoint)corner color:(NSString *)color;
@end
