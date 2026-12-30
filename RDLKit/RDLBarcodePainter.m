/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLBarcodePainter.h"
#import "RDLCompatibility.h"

@implementation RDLBarcodePainter

+ (void)fillRects:(NSArray<NSValue *> *)rects scale:(CGFloat)scale at:(NSPoint)corner color:(NSString *)color {
  if ([rects count] == 0)
    return;
  NSBezierPath *path = [NSBezierPath bezierPath];
  for (NSValue *v in rects) {
    NSRect r = [v rectValue];
    [path appendBezierPathWithRect:NSMakeRect(corner.x + NSMinX(r) * scale, corner.y + NSMinY(r) * scale,
                                              NSWidth(r) * scale, NSHeight(r) * scale)];
  }
  [RDLColorFromHex([color length] ? color : @"#000000") set];
  [path fill];
}

@end
