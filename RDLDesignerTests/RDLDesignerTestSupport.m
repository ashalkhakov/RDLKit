/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLDesignerTestSupport.h"

NSString *RDLColorMismatch(NSColor *actual, NSColor *expected, NSString *what) {
  NSColor *a = [actual colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
  NSColor *b = [expected colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
  if (a == nil)
    return [NSString stringWithFormat:@"%@ has no background colour", what];
  CGFloat ar, ag, ab, aa, br, bg, bb, ba;
  [a getRed:&ar green:&ag blue:&ab alpha:&aa];
  [b getRed:&br green:&bg blue:&bb alpha:&ba];
  if (fabs(ar - br) > 0.01 || fabs(ag - bg) > 0.01 || fabs(ab - bb) > 0.01)
    return [NSString stringWithFormat:@"%@ is (%.2f %.2f %.2f), expected (%.2f %.2f %.2f)",
                                      what, ar, ag, ab, br, bg, bb];
  return nil;
}

NSBitmapImageRep *RDLRenderViewRegion(NSView *view, NSRect rect) {
#if defined(__APPLE__)
  NSBitmapImageRep *rep = [view bitmapImageRepForCachingDisplayInRect:rect];
  [view cacheDisplayInRect:rect toBitmapImageRep:rep];
  return rep;
#else
  NSInteger w = (NSInteger)ceil(NSWidth(rect));
  NSInteger h = (NSInteger)ceil(NSHeight(rect));
  NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                                                                  pixelsWide:w
                                                                  pixelsHigh:h
                                                               bitsPerSample:8
                                                             samplesPerPixel:4
                                                                    hasAlpha:YES
                                                                    isPlanar:NO
                                                              colorSpaceName:NSCalibratedRGBColorSpace
                                                                 bytesPerRow:0
                                                                bitsPerPixel:0];
  NSGraphicsContext *gc = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
  [NSGraphicsContext saveGraphicsState];
  [NSGraphicsContext setCurrentContext:gc];
  NSAffineTransform *t = [NSAffineTransform transform];
  // Calling -drawRect: directly skips the view's own flip, so a flipped view is turned over here.
  if ([view isFlipped]) {
    [t translateXBy:0 yBy:h];
    [t scaleXBy:1 yBy:-1];
  }
  [t translateXBy:-NSMinX(rect) yBy:-NSMinY(rect)];
  [t concat];
  // -displayRectIgnoringOpacity:inContext: comes back blank on GNUstep.
  [view drawRect:rect];
  [gc flushGraphics];
  [NSGraphicsContext restoreGraphicsState];
  return rep;
#endif
}

NSButton *RDLFindButtonTitled(NSView *view, NSString *title) {
  for (NSView *v in [view subviews]) {
    if ([v isKindOfClass:[NSButton class]] &&
        [[(NSButton *)v title] isEqualToString:title])
      return (NSButton *)v;
    NSButton *b = RDLFindButtonTitled(v, title);
    if (b)
      return b;
  }
  return nil;
}

// __FILE__ is relative under gnustep-make; make runs start in the source directory, so the cwd anchors it.
NSString *RDLSourceDirectory(void) {
  NSString *file = @(__FILE__);
  if (![file isAbsolutePath])
    file = [[[NSFileManager defaultManager] currentDirectoryPath]
        stringByAppendingPathComponent:file];
  return [file stringByDeletingLastPathComponent];
}

NSString *RDLDesignerFixture(NSString *name) {
  NSString *tests = [RDLSourceDirectory() stringByDeletingLastPathComponent];
  return [[[tests stringByAppendingPathComponent:@"RDLKitTests"]
      stringByAppendingPathComponent:@"Fixtures"] stringByAppendingPathComponent:name];
}

@implementation RDLDesignerTestCase

// Per test, not +setUp: GNUstep's XCTest does not call +setUp.
- (void)setUp {
  [super setUp];
  [NSApplication sharedApplication];
}

@end
