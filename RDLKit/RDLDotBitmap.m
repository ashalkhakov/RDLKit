/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLDotBitmap.h"
#import "RDLCompatibility.h"

#if defined(GNUSTEP)
// GNUstep turns letters over by the focused view's flip, not the context's.
@interface RDLFlippedGround : NSView
@end
@implementation RDLFlippedGround
- (BOOL)isFlipped {
  return YES;
}
@end
#endif

@implementation RDLDotBitmap {
  NSData *_bits;  // packed, the leftmost dot the high bit, 1 for dark
  NSUInteger _stride;
}

- (instancetype)initWithWidth:(NSUInteger)width height:(NSUInteger)height bits:(NSData *)bits {
  self = [super init];
  if (self) {
    _width = width;
    _height = height;
    _stride = (width + 7) / 8;
    _bits = bits;
  }
  return self;
}

// Luminance, 0 to 255, a byte a dot; nil when no context can be made.
static NSData *RDLDrawnLuminance(NSRange columns, NSRange rows, CGFloat dotsPerInch, BOOL blackGround,
                                 void (^drawing)(void)) {
  RDLPrepareTextSystem();
  NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                                                                  pixelsWide:(NSInteger)columns.length
                                                                  pixelsHigh:(NSInteger)rows.length
                                                               bitsPerSample:8
                                                             samplesPerPixel:4
                                                                    hasAlpha:YES
                                                                    isPlanar:NO
                                                              colorSpaceName:NSDeviceRGBColorSpace
                                                                 bytesPerRow:0
                                                                bitsPerPixel:0];
  NSGraphicsContext *context = rep ? [NSGraphicsContext graphicsContextWithBitmapImageRep:rep] : nil;
  if (context == nil)
    return nil;
#if defined(GNUSTEP)
  NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 10, 10)
                                                 styleMask:NSBorderlessWindowMask
                                                   backing:NSBackingStoreBuffered
                                                     defer:YES];
  [window setReleasedWhenClosed:NO];
  NSView *ground = [[RDLFlippedGround alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)];
  [window setContentView:ground];
  [context lockFocusView:ground inRect:NSZeroRect];
#else
  context = [NSGraphicsContext graphicsContextWithCGContext:[context CGContext] flipped:YES];
#endif
  [NSGraphicsContext saveGraphicsState];
  [NSGraphicsContext setCurrentContext:context];
  [(blackGround ? [NSColor blackColor] : [NSColor whiteColor]) set];
  NSRectFill(NSMakeRect(0, 0, columns.length, rows.length));
  CGFloat scale = dotsPerInch / RDLPointsPerInch;
  NSAffineTransform *t = [NSAffineTransform transform];
  [t translateXBy:-(CGFloat)columns.location yBy:(CGFloat)rows.length + (CGFloat)rows.location];
  [t scaleXBy:scale yBy:-scale];
  [t concat];
  drawing();
  [context flushGraphics];
  [NSGraphicsContext restoreGraphicsState];
#if defined(GNUSTEP)
  [context unlockFocusView:ground needsFlush:NO];
  [window close];
#endif
  const unsigned char *pixels = [rep bitmapData];
  if (pixels == NULL)
    return nil;
  NSInteger rowBytes = [rep bytesPerRow], pixelBytes = [rep bitsPerPixel] / 8;
  NSMutableData *out = [NSMutableData dataWithLength:columns.length * rows.length];
  unsigned char *o = [out mutableBytes];
  for (NSUInteger y = 0; y < rows.length; y++)
    for (NSUInteger x = 0; x < columns.length; x++) {
      const unsigned char *p = pixels + (NSInteger)y * rowBytes + (NSInteger)x * pixelBytes;
      *o++ = (unsigned char)((299 * p[0] + 587 * p[1] + 114 * p[2]) / 1000);
    }
  return out;
}

+ (instancetype)bitmapOfColumns:(NSRange)columns
                           rows:(NSRange)rows
                    dotsPerInch:(CGFloat)dotsPerInch
                    blackGround:(BOOL)blackGround
                         shades:(BOOL)shades
                        drawing:(void (^)(void))drawing {
  if (columns.length == 0 || rows.length == 0)
    return nil;
  NSData *luminance = RDLDrawnLuminance(columns, rows, dotsPerInch, blackGround, drawing);
  if (luminance == nil)
    return nil;
  NSUInteger width = columns.length, height = rows.length, stride = (width + 7) / 8;
  const unsigned char *in = [luminance bytes];
  NSMutableData *bits = [NSMutableData dataWithLength:stride * height];
  unsigned char *out = [bits mutableBytes];
  // Floyd and Steinberg's: what a dot is off by is made up by those after it. Black and white are off by nothing,
  // so line art stays sharp.
  float *error = calloc(2 * (width + 2), sizeof(float));
  if (error == NULL)
    return nil;
  float *here = error, *below = error + width + 2;
  for (NSUInteger y = 0; y < height; y++) {
    for (NSUInteger x = 0; x < width; x++) {
      float wanted = in[y * width + x] + (shades ? here[x + 1] : 0);
      BOOL dark = wanted < 128;
      if (dark)
        out[y * stride + x / 8] |= (unsigned char)(0x80 >> (x % 8));
      float off = wanted - (dark ? 0 : 255);
      here[x + 2] += off * 7 / 16;
      below[x] += off * 3 / 16;
      below[x + 1] += off * 5 / 16;
      below[x + 2] += off * 1 / 16;
    }
    float *spent = here;
    here = below;
    below = spent;
    memset(below, 0, (width + 2) * sizeof(float));
  }
  free(error);
  return [[self alloc] initWithWidth:width height:height bits:bits];
}

- (BOOL)isDarkAtColumn:(NSUInteger)column row:(NSUInteger)row {
  if (column >= _width || row >= _height)
    return NO;
  return (((const unsigned char *)[_bits bytes])[row * _stride + column / 8] & (0x80 >> (column % 8))) != 0;
}

- (RDLDotBitmap *)trimmedToColumn:(NSUInteger *)column row:(NSUInteger *)row {
  NSUInteger left = _width, right = 0, top = _height, bottom = 0;
  for (NSUInteger y = 0; y < _height; y++)
    for (NSUInteger x = 0; x < _width; x++)
      if ([self isDarkAtColumn:x row:y]) {
        left = MIN(left, x);
        right = MAX(right, x + 1);
        top = MIN(top, y);
        bottom = y + 1;
      }
  if (right == 0)
    return nil;
  NSUInteger width = right - left, height = bottom - top, stride = (width + 7) / 8;
  NSMutableData *bits = [NSMutableData dataWithLength:stride * height];
  unsigned char *out = [bits mutableBytes];
  for (NSUInteger y = 0; y < height; y++)
    for (NSUInteger x = 0; x < width; x++)
      if ([self isDarkAtColumn:left + x row:top + y])
        out[y * stride + x / 8] |= (unsigned char)(0x80 >> (x % 8));
  if (column)
    *column = left;
  if (row)
    *row = top;
  return [[RDLDotBitmap alloc] initWithWidth:width height:height bits:bits];
}

// G to Y repeat what follows 1 to 19 times and g to z 20 to 400, added together.
static void RDLAppendRun(NSMutableString *out, unichar digit, NSUInteger count) {
  for (; count > 400; count -= 400)
    [out appendFormat:@"z%C", digit];
  if (count > 1) {
    if (count >= 20)
      [out appendFormat:@"%C", (unichar)('g' + count / 20 - 1)];
    if (count % 20)
      [out appendFormat:@"%C", (unichar)('G' + count % 20 - 1)];
  }
  [out appendFormat:@"%C", digit];
}

- (NSString *)ZPLGraphicField {
  static const char hex[] = "0123456789ABCDEF";
  NSUInteger total = _stride * _height;
  NSMutableString *out = [NSMutableString
      stringWithFormat:@"^GFA,%lu,%lu,%lu,", (unsigned long)total, (unsigned long)total, (unsigned long)_stride];
  const unsigned char *bytes = [_bits bytes];
  for (NSUInteger y = 0; y < _height; y++) {
    const unsigned char *row = bytes + y * _stride;
    if (y > 0 && memcmp(row, row - _stride, _stride) == 0) {
      [out appendString:@":"];
      continue;
    }
    NSUInteger digits = _stride * 2, x = 0;
    while (x < digits) {
      unichar digit = (unichar)hex[x % 2 ? row[x / 2] & 15 : row[x / 2] >> 4];
      NSUInteger end = x + 1;
      while (end < digits && (unichar)hex[end % 2 ? row[end / 2] & 15 : row[end / 2] >> 4] == digit)
        end++;
      // The rest of the row, white or black.
      if (end == digits && digit == '0')
        [out appendString:@","];
      else if (end == digits && digit == 'F')
        [out appendString:@"!"];
      else
        RDLAppendRun(out, digit, end - x);
      x = end;
    }
  }
  return out;
}

@end
