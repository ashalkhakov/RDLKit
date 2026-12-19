/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// Draws an RDL Line; takes the item's own size because the canvas clamps a line's rect, losing its direction.
#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>

@class RDLStyle;

typedef NS_ENUM(NSInteger, RDLLineDirection) {
  RDLLineDirectionUnspecified = 0,
  RDLLineDirectionHorizontal,
  RDLLineDirectionVertical,
  RDLLineDirectionSloped,
};

@interface RDLLinePainter : NSObject

// MS-RDL: no height (or a negative one) is horizontal, no width vertical. In inches, sign and all.
+ (RDLLineDirection)directionForWidth:(CGFloat)width height:(CGFloat)height;

// `scale` multiplies the stroke; the colour is the border's when it states one, else the style's.
+ (void)drawLineOfStyle:(RDLStyle *)style
                 inRect:(NSRect)rect
                  width:(CGFloat)width
                 height:(CGFloat)height
                  scale:(CGFloat)scale;

@end
