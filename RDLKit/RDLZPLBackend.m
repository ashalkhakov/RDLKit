/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLBackend.h"
#import "RDLCompatibility.h"
#import "RDLDotBitmap.h"
#import "RDLLinePainter.h"
#import "RDLReport.h"
#import "RDLTextAttributes.h"
#import "RDLViewInternal.h"

static const CGFloat kRDLZPLDefaultDots = 203;
// Closer in luminance than this, a mark cannot be told from its ground: text hidden in its background's colour.
static const CGFloat kRDLZPLUnseen = 0.04;
// ^A's least height, and ^BY's and ^BQ's greatest module.
static const NSInteger kRDLZPLLeastFont = 10;
static const NSInteger kRDLZPLGreatestBar = 10, kRDLZPLGreatestModule = 100;
// How much of a line may be past a cut before it has to be cut there: its descenders, which most lines do not have.
static const CGFloat kRDLZPLLineSlack = 0.25;
// A QR code stands below its field origin by ^BY's height, which is 10 unless told.
static const NSInteger kRDLZPLQRDrop = 1;

typedef NS_ENUM(NSInteger, RDLZPLMark) {
  RDLZPLMarkNone = 0,
  RDLZPLMarkBlack,
  RDLZPLMarkWhite,
};

static CGFloat RDLLuminance(NSString *color, CGFloat fallback) {
  CGFloat r = 0, g = 0, b = 0, a = 1;
  if (!RDLColorComponents(color, &r, &g, &b, &a))
    return fallback;
  return (0.299 * r + 0.587 * g + 0.114 * b) * a + (1 - a);
}

// Any colour that shows on white is printed black, so pale rules and text are not lost; on black, only what is light.
static RDLZPLMark RDLMarkOf(CGFloat luminance, CGFloat ground) {
  if (fabs(luminance - ground) < kRDLZPLUnseen)
    return RDLZPLMarkNone;
  if (ground >= 0.5)
    return RDLZPLMarkBlack;
  return luminance >= 0.5 ? RDLZPLMarkWhite : RDLZPLMarkNone;
}

static CGFloat RDLPointsOf(RDLLength *length, CGFloat fallback) {
  CGFloat v = length ? [length points] : 0;
  return v > 0 ? v : fallback;
}

// Lines are broken by now, so a space that forbade it is only a space, and one the printer's font has.
static NSString *RDLPlainSpaces(NSString *text) {
  for (NSString *space in @[ @"\u00a0", @"\u202f", @"\u2009", @"\u2007" ])
    text = [text stringByReplacingOccurrencesOfString:space withString:@" "];
  return text;
}

// A field's data; `hex` is set when it needs ^FH, a byte of its own in hexadecimal for each of ZPL's own characters.
static NSString *RDLFieldData(NSString *text, BOOL *hex) {
  NSMutableString *out = [NSMutableString string];
  *hex = NO;
  for (NSUInteger i = 0; i < [text length]; i++) {
    unichar c = [text characterAtIndex:i];
    if (c == '^' || c == '~' || c == '_' || c < ' ' || c == 0x7f) {
      [out appendFormat:@"_%02X", c];
      *hex = YES;
    } else {
      [out appendFormat:@"%C", c];
    }
  }
  return out;
}

static NSString *RDLDataField(NSString *text) {
  BOOL hex = NO;
  NSString *data = RDLFieldData(text, &hex);
  return [NSString stringWithFormat:@"%@^FD%@^FS", hex ? @"^FH" : @"", data];
}

// What a page has been filled with so far, in the order it was.
@interface RDLZPLFill : NSObject
@property (nonatomic, assign) NSRect rect;  // in dots
@property (nonatomic, assign) CGFloat luminance;
@end
@implementation RDLZPLFill
@end

// A textbox's text laid out as the PDF draws it.
@interface RDLZPLText : NSObject
@property (nonatomic, strong) NSAttributedString *string;
@property (nonatomic, strong) NSTextStorage *storage;
@property (nonatomic, strong) NSLayoutManager *layout;
@property (nonatomic, assign) NSRect rect;         // in points; turned, in the turned box's coordinates
@property (nonatomic, strong) NSAffineTransform *turn;  // nil when upright
@end
@implementation RDLZPLText
@end

// One page's commands, as they are written.
@interface RDLZPLLabel : NSObject
- (instancetype)initWithPage:(RDLLaidOutPage *)page backend:(RDLZPLBackend *)backend;
- (NSString *)commands;
@end

@implementation RDLZPLLabel {
  RDLLaidOutPage *_page;
  RDLZPLBackend *_backend;
  CGFloat _dots;   // an inch
  CGFloat _scale;  // a point
  NSRect _paper;   // in dots
  NSMutableString *_out;
  NSMutableArray<RDLZPLFill *> *_fills;
  NSMutableArray<NSValue *> *_inked;
  RDLView *_painter;
}

- (instancetype)initWithPage:(RDLLaidOutPage *)page backend:(RDLZPLBackend *)backend {
  self = [super init];
  if (self) {
    _page = page;
    _backend = backend;
    _dots = backend.dotsPerInch > 0 ? backend.dotsPerInch : kRDLZPLDefaultDots;
    _scale = _dots / RDLPointsPerInch;
    _paper = NSMakeRect(0, 0, MAX(round(page.width * _dots), 1), MAX(round(page.height * _dots), 1));
    _out = [NSMutableString string];
    _fills = [NSMutableArray array];
    _inked = [NSMutableArray array];
  }
  return self;
}

#pragma mark - Dots

- (NSRect)dotsOf:(NSRect)points {
  CGFloat x0 = round(NSMinX(points) * _scale), y0 = round(NSMinY(points) * _scale);
  return NSMakeRect(x0, y0, round(NSMaxX(points) * _scale) - x0, round(NSMaxY(points) * _scale) - y0);
}

- (NSInteger)dotsOfWidth:(CGFloat)points {
  return MAX((NSInteger)round(points * _scale), 1);
}

- (CGFloat)groundAt:(NSRect)dots {
  NSPoint middle = NSMakePoint(NSMidX(dots), NSMidY(dots));
  for (RDLZPLFill *fill in [_fills reverseObjectEnumerator])
    if (middle.x >= NSMinX(fill.rect) && middle.x <= NSMaxX(fill.rect) && middle.y >= NSMinY(fill.rect) &&
        middle.y <= NSMaxY(fill.rect))
      return fill.luminance;
  return 1;
}

- (BOOL)isInkedIn:(NSRect)dots {
  for (NSValue *v in _inked)
    if (NSIntersectsRect([v rectValue], dots))
      return YES;
  return NO;
}

- (void)inked:(NSRect)dots {
  [_inked addObject:[NSValue valueWithRect:dots]];
}

#pragma mark - Boxes

// Nothing for a rectangle off the label: a field origin cannot be negative.
- (void)fillDots:(NSRect)dots white:(BOOL)white {
  dots = NSIntersectionRect(dots, _paper);
  NSInteger w = (NSInteger)NSWidth(dots), h = (NSInteger)NSHeight(dots);
  if (w < 1 || h < 1)
    return;
  [_out appendFormat:@"^FO%ld,%ld^GB%ld,%ld,%ld%@^FS\n", (long)NSMinX(dots), (long)NSMinY(dots), (long)w, (long)h,
                     (long)MIN(w, h), white ? @",W" : @""];
  if (!white)
    [self inked:dots];
}

- (void)markDots:(NSRect)dots luminance:(CGFloat)luminance within:(NSRect)cut {
  RDLZPLMark mark = RDLMarkOf(luminance, [self groundAt:dots]);
  if (mark != RDLZPLMarkNone)
    [self fillDots:NSIntersectionRect(dots, cut) white:mark == RDLZPLMarkWhite];
}

// A rule along x or y, centred on `at`.
- (void)ruleAcross:(BOOL)across
                at:(CGFloat)at
              from:(CGFloat)from
                to:(CGFloat)to
             width:(CGFloat)points
             style:(RDLBorderStyle)style
         luminance:(CGFloat)luminance
            within:(NSRect)cut {
  if (style == RDLBorderStyleDouble) {
    CGFloat third = points / 3;
    for (NSNumber *side in @[ @(-third), @(third) ])
      [self ruleAcross:across
                    at:at + [side doubleValue]
                  from:from
                    to:to
                 width:third
                 style:RDLBorderStyleSolid
             luminance:luminance
                within:cut];
    return;
  }
  NSInteger thick = [self dotsOfWidth:points];
  CGFloat edge = round(at * _scale - thick / 2.0);
  CGFloat dash = to - from, gap = 0;
  if (style == RDLBorderStyleDashed) {
    dash = 6;
    gap = 4;
  } else if (style == RDLBorderStyleDotted) {
    dash = 2;
    gap = 3;
  }
  for (CGFloat start = from; start < to && dash > 0; start += dash + gap) {
    CGFloat a = round(start * _scale), b = round(MIN(start + dash, to) * _scale);
    [self markDots:across ? NSMakeRect(a, edge, b - a, thick) : NSMakeRect(edge, a, thick, b - a)
         luminance:luminance
            within:cut];
  }
}

- (void)drawBordersOf:(RDLStyle *)style inRect:(NSRect)r within:(NSRect)cut {
  if (style == nil)
    return;
  RDLBorder *top = [style borderForEdge:RDLBoxEdgeTop], *bottom = [style borderForEdge:RDLBoxEdgeBottom];
  RDLBorder *left = [style borderForEdge:RDLBoxEdgeLeft], *right = [style borderForEdge:RDLBoxEdgeRight];
  // One box where all four are alike and nothing is cut away.
  BOOL alike = top != nil && bottom != nil && left != nil && right != nil && top.style == RDLBorderStyleSolid;
  for (RDLBorder *b in alike ? @[ bottom, left, right ] : @[])
    alike = alike && b.style == top.style && RDLPointsOf(b.width, 1) == RDLPointsOf(top.width, 1) &&
            RDLLuminance(b.color, 0) == RDLLuminance(top.color, 0);
  if (alike) {
    NSInteger thick = [self dotsOfWidth:RDLPointsOf(top.width, 1)];
    NSRect inner = [self dotsOf:r];
    CGFloat out = floor(thick / 2.0);
    NSRect box = NSMakeRect(NSMinX(inner) - out, NSMinY(inner) - out, NSWidth(inner) + thick, NSHeight(inner) + thick);
    RDLZPLMark mark = RDLMarkOf(RDLLuminance(top.color, 0), [self groundAt:inner]);
    if (mark == RDLZPLMarkNone)
      return;
    if (NSContainsRect(cut, box) && NSContainsRect(_paper, box) && MIN(NSWidth(box), NSHeight(box)) > 2 * thick) {
      [_out appendFormat:@"^FO%ld,%ld^GB%ld,%ld,%ld%@^FS\n", (long)NSMinX(box), (long)NSMinY(box), (long)NSWidth(box),
                         (long)NSHeight(box), (long)thick, mark == RDLZPLMarkWhite ? @",W" : @""];
      if (mark == RDLZPLMarkBlack)
        [self inked:box];
      return;
    }
  }
  for (NSNumber *edge in @[ @(RDLBoxEdgeTop), @(RDLBoxEdgeBottom), @(RDLBoxEdgeLeft), @(RDLBoxEdgeRight) ]) {
    RDLBoxEdge e = (RDLBoxEdge)[edge integerValue];
    RDLBorder *b = [style borderForEdge:e];
    if (b == nil)
      continue;
    BOOL across = e == RDLBoxEdgeTop || e == RDLBoxEdgeBottom;
    CGFloat at = e == RDLBoxEdgeTop    ? NSMinY(r)
                 : e == RDLBoxEdgeBottom ? NSMaxY(r)
                 : e == RDLBoxEdgeLeft   ? NSMinX(r)
                                         : NSMaxX(r);
    [self ruleAcross:across
                  at:at
                from:across ? NSMinX(r) : NSMinY(r)
                  to:across ? NSMaxX(r) : NSMaxY(r)
               width:RDLPointsOf(b.width, 1)
               style:b.style
           luminance:RDLLuminance(b.color, 0)
              within:cut];
  }
}

- (void)drawLine:(RDLLaidOutItem *)item inRect:(NSRect)r within:(NSRect)cut {
  RDLBorder *border = item.style.border;
  CGFloat width = RDLPointsOf(border.width, 1);
  CGFloat luminance = RDLLuminance([border.color length] ? border.color : item.style.color, 0);
  RDLLineDirection direction = [RDLLinePainter directionForWidth:item.w height:item.h];
  if (direction != RDLLineDirectionSloped) {
    BOOL across = direction == RDLLineDirectionHorizontal;
    [self ruleAcross:across
                  at:across ? NSMinY(r) : NSMinX(r)
                from:across ? NSMinX(r) : NSMinY(r)
                  to:across ? NSMaxX(r) : NSMaxY(r)
               width:width
               style:border.style
           luminance:luminance
              within:cut];
    return;
  }
  // As a picture rather than ^GD: the PDF's line, at any slope and dash.
  [self drawPictureOf:item inRect:r within:cut shades:NO];
}

#pragma mark - Graphics

// `points` is the area drawn in; on black, the area is cleared first and the ground is part of the picture.
- (void)drawGraphicIn:(NSRect)points within:(NSRect)cut shades:(BOOL)shades drawing:(void (^)(void))drawing {
  NSRect dots = NSIntersectionRect(NSIntersectionRect([self dotsOf:points], cut), _paper);
  if (NSWidth(dots) < 1 || NSHeight(dots) < 1)
    return;
  BOOL black = [self groundAt:dots] < 0.5;
  RDLDotBitmap *bitmap =
      [RDLDotBitmap bitmapOfColumns:NSMakeRange((NSUInteger)NSMinX(dots), (NSUInteger)NSWidth(dots))
                               rows:NSMakeRange((NSUInteger)NSMinY(dots), (NSUInteger)NSHeight(dots))
                        dotsPerInch:_dots
                        blackGround:black
                             shades:shades
                            drawing:drawing];
  if (black && bitmap != nil)
    [self fillDots:dots white:YES];
  NSUInteger column = 0, row = 0;
  bitmap = [bitmap trimmedToColumn:&column row:&row];
  if (bitmap == nil)
    return;
  NSRect at = NSMakeRect(NSMinX(dots) + column, NSMinY(dots) + row, bitmap.width, bitmap.height);
  [_out appendFormat:@"^FO%ld,%ld%@^FS\n", (long)NSMinX(at), (long)NSMinY(at), [bitmap ZPLGraphicField]];
  [self inked:at];
}

// As the PDF draws the item, without its background and borders, which are the printer's own.
- (void)drawPictureOf:(RDLLaidOutItem *)item inRect:(NSRect)r within:(NSRect)cut shades:(BOOL)shades {
  if (_painter == nil)
    _painter = [[RDLView alloc] initWithFrame:NSZeroRect];
  RDLStyle *whole = item.style;
  BOOL line = [item isKindOfClass:[RDLLaidOutLine class]];
  if (!line) {
    RDLStyle *bare = [RDLStyle styleByMerging:nil over:whole];
    bare.border = bare.borderTop = bare.borderBottom = bare.borderLeft = bare.borderRight = nil;
    if (![item isKindOfClass:[RDLLaidOutRectangle class]])
      bare.backgroundColor = nil;
    item.style = bare;
  }
  // A line's own width is outside its box.
  CGFloat over = line ? RDLPointsOf(whole.border.width, 1) : 0;
  [self drawGraphicIn:NSInsetRect(r, -over, -over)
               within:cut
               shades:shades
              drawing:^{ [self->_painter drawItem:item inRect:r cutTo:NSZeroRect]; }];
  item.style = whole;
}

- (void)fillBackgroundOf:(RDLLaidOutItem *)item inRect:(NSRect)r within:(NSRect)cut {
  RDLStyle *style = item.style;
  NSRect dots = NSIntersectionRect([self dotsOf:r], cut);
  if (NSIsEmptyRect(dots))
    return;
  if (!RDLColorIsTransparent(style.backgroundColor)) {
    CGFloat luminance = RDLLuminance(style.backgroundColor, 1);
    BOOL white = luminance >= 0.5;
    // White on bare paper needs no command.
    if (!white || [self isInkedIn:dots])
      [self fillDots:dots white:white];
    RDLZPLFill *fill = [[RDLZPLFill alloc] init];
    fill.rect = dots;
    fill.luminance = luminance;
    [_fills addObject:fill];
  }
  BOOL gradient = style.backgroundGradientType != RDLGradientTypeUnspecified &&
                  style.backgroundGradientType != RDLGradientTypeNone &&
                  !RDLColorIsTransparent(style.backgroundGradientEndColor);
  if (!gradient && [item.backgroundImageData length] == 0 && [item.backgroundImageSrc length] == 0)
    return;
  RDLLaidOutRectangle *back = [[RDLLaidOutRectangle alloc] init];
  back.style = style;
  back.backgroundImageData = item.backgroundImageData;
  back.backgroundImageSrc = item.backgroundImageSrc;
  back.backgroundRepeat = item.backgroundRepeat;
  back.backgroundPosition = item.backgroundPosition;
  [self drawPictureOf:back inRect:r within:cut shades:YES];
}

#pragma mark - Codes

// Not the other matrix codes: a printer chooses their size by its own reading of the text, which may not be the
// pattern's, and one larger would not stay in its box.
static BOOL RDLPrinterDraws(RDLBarcodeSymbology symbology) {
  return symbology == RDLBarcodeSymbologyQRCode || symbology == RDLBarcodeSymbologyCode128 ||
         symbology == RDLBarcodeSymbologyCode39 || symbology == RDLBarcodeSymbologyITF14;
}

// A GTIN-14 with its check digit, which its text may leave to the code.
static NSString *RDLWithCheckDigit(NSString *digits) {
  if ([digits length] != 13)
    return digits;
  NSInteger sum = 0;
  for (NSUInteger i = 0; i < 13; i++)
    sum += ([digits characterAtIndex:i] - '0') * (i % 2 ? 1 : 3);
  return [digits stringByAppendingFormat:@"%ld", (long)((10 - sum % 10) % 10)];
}

// The printer's own, sized by the pattern the PDF draws, so the code is as large and stands where it does there.
- (void)drawCode:(RDLLaidOutBarcode *)code inRect:(NSRect)r within:(NSRect)cut {
  RDLBarcodePattern *pattern = code.pattern;
  if (pattern == nil)
    return;
  NSRect box = [self dotsOf:r];
  BOOL bars = pattern.rows == 1;
  CGFloat across = NSWidth(box) / pattern.columns;
  NSInteger module = (NSInteger)floor((bars ? across : MIN(across, NSHeight(box) / pattern.rows)) + 0.001);
  module = MIN(module, bars ? kRDLZPLGreatestBar : kRDLZPLGreatestModule);
  BOOL black = RDLMarkOf(RDLLuminance(code.style.color, 0), [self groundAt:box]) == RDLZPLMarkBlack;
  if (!RDLPrinterDraws(pattern.symbology) || module < 1 || !black || !NSContainsRect(NSIntersectionRect(cut, _paper), box)) {
    CGFloat dots = code.dotsPerInch;
    code.dotsPerInch = _dots;
    [self drawPictureOf:code inRect:r within:cut shades:NO];
    code.dotsPerInch = dots;
    return;
  }
  // The quiet zone is the pattern's and not the printer's.
  NSInteger quiet = 0;
  while (quiet < pattern.columns && ![pattern isDarkAtColumn:quiet row:bars ? 0 : quiet])
    quiet++;
  NSInteger x = (NSInteger)round(NSMidX(box) - module * pattern.columns / 2.0) + quiet * module;
  NSInteger y = bars ? (NSInteger)NSMinY(box)
                     : (NSInteger)round(NSMidY(box) - module * pattern.rows / 2.0) + quiet * module;
  long height = (long)NSHeight(box);
  NSString *field = nil;
  switch (pattern.symbology) {
  case RDLBarcodeSymbologyQRCode:
    // M as the pattern has it, and A: the printer reads the data as whatever is shortest.
    y = MAX(y - kRDLZPLQRDrop, 0);
    field = [NSString stringWithFormat:@"^BY2,3,%ld^BQN,2,%ld%@", (long)kRDLZPLQRDrop, (long)module,
                                       RDLDataField([@"MA," stringByAppendingString:pattern.text])];
    break;
  case RDLBarcodeSymbologyCode39:
    // The pattern's wide bars are two modules, and an ITF-14's three.
    field = [NSString stringWithFormat:@"^BY%ld,2^B3N,N,%ld,N,N%@", (long)module, height, RDLDataField(pattern.text)];
    break;
  case RDLBarcodeSymbologyITF14:
    field = [NSString stringWithFormat:@"^BY%ld,3^B2N,%ld,N,N,N%@", (long)module, height,
                                       RDLDataField(RDLWithCheckDigit(pattern.text))];
    break;
  default:
    field = [NSString stringWithFormat:@"^BY%ld^BCN,%ld,N,N,N,N%@", (long)module, height,
                                       RDLDataField([self code128DataOf:pattern])];
    break;
  }
  [_out appendFormat:@"^FO%ld,%ld%@\n", (long)x, (long)y, field];
  [self inked:box];
}

// The same symbols the pattern has: >: starts in set B and >; in C, >6 and >5 change to them, and >0 is a >.
- (NSString *)code128DataOf:(RDLBarcodePattern *)pattern {
  enum { kToC = 99, kToB = 100, kStartC = 105 };
  BOOL inC = [[pattern.symbols firstObject] integerValue] == kStartC;
  NSMutableString *data = [NSMutableString stringWithString:inC ? @">;" : @">:"];
  // Not the start, and not the check and the stop, which the printer adds.
  for (NSUInteger i = 1; i + 2 < [pattern.symbols count]; i++) {
    NSInteger symbol = [pattern.symbols[i] integerValue];
    if (inC && symbol == kToB) {
      [data appendString:@">6"];
      inC = NO;
    } else if (!inC && symbol == kToC) {
      [data appendString:@">5"];
      inC = YES;
    } else if (inC) {
      [data appendFormat:@"%02ld", (long)symbol];
    } else {
      unichar c = (unichar)(symbol + ' ');
      if (c == '>')
        [data appendString:@">0"];
      else
        [data appendFormat:@"%C", c];
    }
  }
  return data;
}

#pragma mark - Text

- (RDLZPLText *)layOutTextOf:(RDLLaidOutTextbox *)item inRect:(NSRect)box {
  RDLStyle *style = item.style;
  RDLZPLText *text = [[RDLZPLText alloc] init];
  text.string = [item.spans count]
                    ? [RDLTextAttributes attributedStringForParagraphs:item.spans baseStyle:style scale:1]
                    : [RDLTextAttributes attributedStringForText:item.text style:style scale:1];
  if ([text.string length] == 0)
    return nil;
  NSRect r = box;
  BOOL right = style.writingMode == RDLWritingModeVertical, left = style.writingMode == RDLWritingModeRotate270;
  if (right || left) {
    text.turn = [NSAffineTransform transform];
    [text.turn translateXBy:NSMidX(box) yBy:NSMidY(box)];
    [text.turn rotateByDegrees:right ? 90 : -90];
    r = NSMakeRect(-NSHeight(box) / 2, -NSWidth(box) / 2, NSHeight(box), NSWidth(box));
  }
  CGFloat padL = RDLPointsOf(style.paddingLeft, 0), padT = RDLPointsOf(style.paddingTop, 0);
  r = NSMakeRect(NSMinX(r) + padL, NSMinY(r) + padT, NSWidth(r) - padL - RDLPointsOf(style.paddingRight, 0),
                 NSHeight(r) - padT - RDLPointsOf(style.paddingBottom, 0));
  if (NSWidth(r) <= 0)
    return nil;
  text.storage = [[NSTextStorage alloc] initWithAttributedString:text.string];
  text.layout = [[NSLayoutManager alloc] init];
  [text.layout setUsesFontLeading:NO];
  NSTextContainer *container = [[NSTextContainer alloc] initWithContainerSize:NSMakeSize(NSWidth(r), CGFLOAT_MAX)];
  [container setLineFragmentPadding:0];
  [text.layout addTextContainer:container];
  [text.storage addLayoutManager:text.layout];
  (void)[text.layout glyphRangeForTextContainer:container];
  CGFloat spare = NSHeight(r) - NSHeight([text.layout usedRectForTextContainer:container]);
  if (spare > 0 && style.verticalAlign == RDLVerticalAlignMiddle)
    r.origin.y += spare / 2;
  else if (spare > 0 && style.verticalAlign == RDLVerticalAlignBottom)
    r.origin.y += spare;
  text.rect = r;
  return text;
}

- (void)eachLineOf:(RDLZPLText *)text do:(void (^)(NSRect used, NSRange glyphs))line {
  NSUInteger glyphs = [text.layout numberOfGlyphs], index = 0;
  while (index < glyphs) {
    NSRange range = NSMakeRange(0, 0);
    NSRect used = [text.layout lineFragmentUsedRectForGlyphAtIndex:index effectiveRange:&range];
    if (range.length == 0)
      break;
    line(NSOffsetRect(used, NSMinX(text.rect), NSMinY(text.rect)), range);
    index = NSMaxRange(range);
  }
}

// "0" and the like, or a font's file; nil when the run has to be a graphic.
- (NSString *)printerFontFor:(RDLStyle *)style saying:(NSString *)said {
  if (style.fontStyle == RDLFontStyleItalic || RDLFontWeightIsBold(style.fontWeight)) {
    NSString *face = [NSString stringWithFormat:@"%@%@%@", style.fontFamily ?: @"",
                                                RDLFontWeightIsBold(style.fontWeight) ? @" Bold" : @"",
                                                style.fontStyle == RDLFontStyleItalic ? @" Italic" : @""];
    if (_backend.printerFonts[face])
      return _backend.printerFonts[face];
    if (style.fontStyle == RDLFontStyleItalic || _backend.printerFonts[style.fontFamily ?: @""])
      return nil;
  }
  NSString *named = _backend.printerFonts[style.fontFamily ?: @""];
  if (named)
    return named;
  return [RDLPlainSpaces(said) canBeConvertedToEncoding:NSWindowsCP1252StringEncoding] ? @"0" : nil;
}

static BOOL RDLStyleIsPlain(RDLStyle *style) {
  return (style.textDecoration == RDLTextDecorationUnspecified || style.textDecoration == RDLTextDecorationNone) &&
         (style.textEffect == RDLTextEffectUnspecified || style.textEffect == RDLTextEffectNone) &&
         style.direction != RDLLayoutDirectionRTL;
}

// The runs of a textbox as (style, text), for deciding how it is sent.
- (BOOL)canPrintTextOf:(RDLLaidOutTextbox *)item {
  if (_backend.textAsGraphics)
    return NO;
  if ([item.spans count] == 0)
    return RDLStyleIsPlain(item.style) && [self printerFontFor:item.style saying:item.text ?: @""] != nil;
  for (NSString *marker in [RDLTextAttributes listMarkersForParagraphs:item.spans])
    if ([self printerFontFor:item.style saying:marker] == nil)
      return NO;
  for (RDLLaidOutParagraph *paragraph in item.spans)
    for (RDLLaidOutRun *run in paragraph.runs) {
      RDLStyle *style = [RDLStyle styleByMerging:run.style over:item.style];
      if (!RDLStyleIsPlain(style) || [self printerFontFor:style saying:run.text ?: @""] == nil)
        return NO;
    }
  return YES;
}

// The style of each character, by the same walk RDLTextAttributes makes: a marker, then the runs, then a line break.
- (NSArray<RDLStyle *> *)stylesOf:(RDLLaidOutTextbox *)item length:(NSUInteger)length {
  NSMutableArray<RDLStyle *> *styles = [NSMutableArray arrayWithCapacity:length];
  void (^add)(RDLStyle *, NSUInteger) = ^(RDLStyle *style, NSUInteger count) {
    while (count-- > 0)
      [styles addObject:style];
  };
  NSArray<NSString *> *markers = [RDLTextAttributes listMarkersForParagraphs:item.spans];
  NSUInteger at = 0;
  for (RDLLaidOutParagraph *paragraph in item.spans) {
    if (at > 0)
      add(item.style, 1);
    NSString *marker = markers[at++];
    if ([marker length])
      add(item.style, [marker length] + 1);
    for (RDLLaidOutRun *run in paragraph.runs)
      add([RDLStyle styleByMerging:run.style over:item.style], [run.text length]);
  }
  if ([styles count] < length)
    add(item.style ?: [RDLStyle defaultStyle], length - [styles count]);
  return styles;
}

- (void)drawText:(RDLLaidOutTextbox *)item inRect:(NSRect)box within:(NSRect)cut {
  RDLZPLText *text = [self layOutTextOf:item inRect:box];
  if (text == nil)
    return;
  CGFloat ground = [self groundAt:[self dotsOf:box]];
  NSRect seen = NSIntersectionRect([self dotsOf:box], cut);
  BOOL native = [self canPrintTextOf:item];
  NSMutableArray<NSValue *> *lines = [NSMutableArray array];
  __block BOOL whole = YES;
  [self eachLineOf:text
                do:^(NSRect used, NSRange glyphs) {
                  NSRect onPage = [self dotsOf:text.turn ? [self turned:used by:text.turn] : used];
                  CGFloat dx = text.turn ? kRDLZPLLineSlack * NSWidth(onPage) : 0;
                  CGFloat dy = text.turn ? 0 : kRDLZPLLineSlack * NSHeight(onPage);
                  if (NSIsEmptyRect(NSIntersectionRect(NSInsetRect(onPage, dx, dy), seen)))
                    return;
                  // Along the line only by rounding: what the printer sets is narrower than what was laid out.
                  if (!NSContainsRect(NSInsetRect(seen, text.turn ? -dx : -2, text.turn ? -2 : -dy), onPage))
                    whole = NO;
                  [lines addObject:[NSValue valueWithRange:glyphs]];
                }];
  if ([lines count] == 0)
    return;
  if (!native || !whole) {
    [self drawTextGraphic:text of:item ground:ground within:seen];
    return;
  }
  NSArray<RDLStyle *> *styles = [self stylesOf:item length:[text.string length]];
  for (NSValue *v in lines)
    [self printLine:[v rangeValue] of:text styles:styles ground:ground];
}

- (NSRect)turned:(NSRect)r by:(NSAffineTransform *)t {
  NSPoint a = [t transformPoint:NSMakePoint(NSMinX(r), NSMinY(r))];
  NSPoint b = [t transformPoint:NSMakePoint(NSMaxX(r), NSMaxY(r))];
  return NSMakeRect(MIN(a.x, b.x), MIN(a.y, b.y), fabs(a.x - b.x), fabs(a.y - b.y));
}

// A field for each run of one style; tabs only move.
- (void)printLine:(NSRange)glyphs of:(RDLZPLText *)text styles:(NSArray<RDLStyle *> *)styles ground:(CGFloat)ground {
  NSString *string = [text.string string];
  NSRange line = [text.layout characterRangeForGlyphRange:glyphs actualGlyphRange:NULL];
  NSCharacterSet *blank = [NSCharacterSet whitespaceAndNewlineCharacterSet];
  while (line.length > 0 && [blank characterIsMember:[string characterAtIndex:NSMaxRange(line) - 1]])
    line.length--;
  NSMutableArray<NSValue *> *runs = [NSMutableArray array];
  for (NSUInteger at = line.location; at < NSMaxRange(line);) {
    if ([string characterAtIndex:at] == '\t') {
      at++;
      continue;
    }
    NSUInteger end = at + 1;
    while (end < NSMaxRange(line) && styles[end] == styles[at] && [string characterAtIndex:end] != '\t')
      end++;
    [runs addObject:[NSValue valueWithRange:NSMakeRange(at, end - at)]];
    at = end;
  }
  NSRect used = [text.layout lineFragmentUsedRectForGlyphAtIndex:glyphs.location effectiveRange:NULL];
  NSRect fragment = [text.layout lineFragmentRectForGlyphAtIndex:glyphs.location effectiveRange:NULL];
  for (NSValue *v in runs) {
    NSRange run = [v rangeValue];
    NSString *said = [string substringWithRange:run];
    RDLStyle *style = styles[run.location];
    if ([[said stringByTrimmingCharactersInSet:blank] length] == 0)
      continue;
    RDLZPLMark mark = RDLMarkOf(RDLLuminance(style.color, 0), ground);
    if (mark == RDLZPLMarkNone)
      continue;
    NSUInteger glyph = [text.layout glyphRangeForCharacterRange:NSMakeRange(run.location, 1)
                                           actualCharacterRange:NULL].location;
    NSPoint start = [text.layout locationForGlyphAtIndex:glyph];
    start.x += NSMinX(fragment) + NSMinX(text.rect);
    start.y += NSMinY(fragment) + NSMinY(text.rect);
    NSParagraphStyle *paragraph = [text.string attribute:NSParagraphStyleAttributeName
                                                 atIndex:run.location
                                          effectiveRange:NULL];
    // The printer's letters are not as wide as those laid out with, so it places what is not flush left itself.
    NSTextAlignment alignment = [runs count] == 1 ? [paragraph alignment] : NSLeftTextAlignment;
    [self printText:RDLPlainSpaces(said)
               font:[self printerFontFor:style saying:said]
             height:RDLPointsOf(style.fontSize, 10)
                 at:start
              right:NSMinX(used) + NSMinX(text.rect) + NSWidth(used)
          alignment:alignment
               turn:text.turn
            reverse:mark == RDLZPLMarkWhite];
  }
}

- (void)printText:(NSString *)said
             font:(NSString *)font
           height:(CGFloat)points
               at:(NSPoint)start
            right:(CGFloat)right
        alignment:(NSTextAlignment)alignment
             turn:(NSAffineTransform *)turn
          reverse:(BOOL)reverse {
  NSInteger height = MAX((NSInteger)round(points * _scale), kRDLZPLLeastFont);
  // ^FB takes a backslash for a command of its own, and is not turned with the text here.
  BOOL block = turn == nil && (alignment == NSCenterTextAlignment || alignment == NSRightTextAlignment) &&
               [said rangeOfString:@"\\"].location == NSNotFound;
  NSPoint at = turn ? [turn transformPoint:start] : start;
  NSInteger x = (NSInteger)round(at.x * _scale), y = (NSInteger)round(at.y * _scale);
  NSString *placed = @"";
  if (block) {
    // As wide as the label allows, since a block too narrow for its text prints one word over another.
    CGFloat end = round(right * _scale);
    if (alignment == NSRightTextAlignment) {
      x = 0;
      placed = [NSString stringWithFormat:@"^FB%ld,1,0,R", (long)MAX(end, 1)];
    } else {
      CGFloat middle = (start.x * _scale + end) / 2, reach = MIN(middle, NSMaxX(_paper) - middle);
      x = (NSInteger)round(middle - reach);
      placed = [NSString stringWithFormat:@"^FB%ld,1,0,C", (long)MAX(round(2 * reach), 1)];
    }
  }
  // ^FT places a baseline.
  NSString *way = turn == nil ? @"N" : [turn transformStruct].m12 > 0 ? @"R" : @"B";
  NSString *set = [font length] == 1
                      ? [NSString stringWithFormat:@"^A%@%@,%ld", font, way, (long)height]
                      : [NSString stringWithFormat:@"^A@%@,%ld,%ld,%@", way, (long)height, (long)height, font];
  [_out appendFormat:@"^FT%ld,%ld%@%@%@%@\n", (long)MAX(x, 0), (long)MAX(y, 0), set, placed, reverse ? @"^FR" : @"",
                     RDLDataField(said)];
}

// In one colour, cut at the middle, so that pale text is as solid as black.
- (void)drawTextGraphic:(RDLZPLText *)text of:(RDLLaidOutTextbox *)item ground:(CGFloat)ground within:(NSRect)seen {
  NSMutableAttributedString *plain = [text.string mutableCopy];
  NSColor *ink = ground < 0.5 ? [NSColor whiteColor] : [NSColor blackColor];
  NSArray<RDLStyle *> *styles = [self stylesOf:item length:[plain length]];
  for (NSUInteger at = 0; at < [plain length];) {
    NSUInteger end = at + 1;
    while (end < [plain length] && styles[end] == styles[at])
      end++;
    BOOL shown = RDLMarkOf(RDLLuminance(styles[at].color, 0), ground) != RDLZPLMarkNone;
    [plain addAttribute:NSForegroundColorAttributeName
                  value:shown ? ink : [NSColor clearColor]
                  range:NSMakeRange(at, end - at)];
    at = end;
  }
  [plain removeAttribute:NSShadowAttributeName range:NSMakeRange(0, [plain length])];
  NSRect points = NSMakeRect(NSMinX(seen) / _scale, NSMinY(seen) / _scale, NSWidth(seen) / _scale,
                             NSHeight(seen) / _scale);
  [self drawGraphicIn:points
               within:seen
               shades:NO
              drawing:^{
                [text.turn concat];
                // The cut is the bitmap's edge.
                [RDLTextAttributes drawText:plain inTextRect:text.rect clippedTo:NSInsetRect(text.rect, -1e4, -1e4)];
                if (item.style.textDecoration != RDLTextDecorationOverline)
                  return;
                [ink set];
                [self eachLineOf:text
                              do:^(NSRect used, NSRange glyphs) {
                                RDL_UNUSED(glyphs);
                                NSRectFill(NSMakeRect(NSMinX(used), NSMinY(used), NSWidth(used), 1));
                              }];
              }];
}

#pragma mark - The page

- (void)drawItem:(RDLLaidOutItem *)item {
  NSRect r = NSMakeRect(item.x * RDLPointsPerInch, item.y * RDLPointsPerInch, item.w * RDLPointsPerInch,
                        item.h * RDLPointsPerInch);
  // Cut as RDLView cuts it: at the item's piece, or the body band.
  NSRect cut = NSInsetRect(_paper, -NSWidth(_paper), -NSHeight(_paper));
  CGFloat top = item.inPiece ? item.pieceTop : _page.bodyTop, bottom = item.inPiece ? item.pieceBottom : _page.bodyBottom;
  if ((item.inPiece || item.region == RDLLaidOutRegionBody) && (item.y < top || item.y + item.h > bottom))
    cut = [self dotsOf:NSMakeRect(-_page.width * RDLPointsPerInch, top * RDLPointsPerInch,
                                  3 * _page.width * RDLPointsPerInch, (bottom - top) * RDLPointsPerInch)];
  if ([item isKindOfClass:[RDLLaidOutLine class]]) {
    [self drawLine:item inRect:r within:cut];
    return;
  }
  [self fillBackgroundOf:item inRect:r within:cut];
  if ([item isKindOfClass:[RDLLaidOutTextbox class]])
    [self drawText:(RDLLaidOutTextbox *)item inRect:r within:cut];
  else if ([item isKindOfClass:[RDLLaidOutBarcode class]])
    [self drawCode:(RDLLaidOutBarcode *)item inRect:r within:cut];
  else if ([item isKindOfClass:[RDLLaidOutImage class]] || [item isKindOfClass:[RDLLaidOutChart class]])
    [self drawPictureOf:item inRect:r within:cut shades:YES];
  [self drawBordersOf:item.style inRect:r within:cut];
}

- (NSString *)commands {
  // ^CI28: the field data is UTF-8.
  [_out setString:[NSString stringWithFormat:@"^XA\n^CI28\n^PW%ld\n^LL%ld\n^LH0,0\n", (long)NSWidth(_paper),
                                             (long)NSHeight(_paper)]];
  for (RDLLaidOutItem *item in _page.items)
    [self drawItem:item];
  [_out appendString:@"^XZ\n"];
  return _out;
}

@end

@implementation RDLZPLBackend

- (instancetype)init {
  self = [super init];
  if (self)
    _dotsPerInch = kRDLZPLDefaultDots;
  return self;
}

- (NSString *)name {
  return @"ZPL";
}

- (NSString *)pathExtension {
  return @"zpl";
}

- (NSString *)stringForPages:(NSArray<RDLLaidOutPage *> *)pages {
  RDLPrepareTextSystem();
  NSMutableString *out = [NSMutableString string];
  for (RDLLaidOutPage *page in pages)
    [out appendString:[[[RDLZPLLabel alloc] initWithPage:page backend:self] commands]];
  return out;
}

+ (NSString *)ZPLStringForPages:(NSArray<RDLLaidOutPage *> *)pages {
  return [[[self alloc] init] stringForPages:pages];
}

- (NSData *)renderPages:(NSArray<RDLLaidOutPage *> *)pages title:(NSString *)title {
  RDL_UNUSED(title);
  return [[self stringForPages:pages] dataUsingEncoding:NSUTF8StringEncoding];
}

@end
