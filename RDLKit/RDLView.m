#import "RDLView.h"
#import "RDLViewInternal.h"
#import "RDLChartRenderer.h"
#import "RDLTextAttributes.h"
#import "RDLBorderPainter.h"
#import "RDLLinePainter.h"
#import "RDLBarcodePainter.h"
#import "RDLReport.h"
#import "RDLLayoutEngine.h"
#import "RDLCompatibility.h"

// The view PDFs are made from: page content without the preview's backdrop, frame and gaps.
@interface RDLView (RDLPageDrawing)
- (void)drawItemsOfPage:(RDLLaidOutPage *)page atY:(CGFloat)originY;
@end

@interface RDLPrintView : RDLView
// The print job's name; nil for the view's own (its window's or document's).
@property(nonatomic, copy) NSString *jobTitle;
@end

@interface RDLView (RDLPrinting)
- (RDLPrintView *)printViewWithInfo:(NSPrintInfo **)outInfo fromInfo:(NSPrintInfo *)given;
@end

// A report with no pages yet is shown on a US Letter page.
static const CGFloat kRDLEmptyPageWidth = 8.5;
static const CGFloat kRDLEmptyPageHeight = 11.0;
static const CGFloat kPageGap = 18.0;

// In points, or `fallback` when it says nothing.
static CGFloat RDLViewPt(RDLLength *length, CGFloat fallback) {
  CGFloat v = length ? [length points] : 0;
  return v > 0 ? v : fallback;
}



static NSDictionary *RDLViewAttrs(RDLStyle *style, RDLTextAlign paraAlign) {
  return [RDLTextAttributes attributesForStyle:style paragraphAlign:paraAlign scale:1.0];
}

static NSAttributedString *RDLSpansAttributed(RDLLaidOutTextbox *it) {
  return [RDLTextAttributes attributedStringForParagraphs:it.spans
                                               baseStyle:it.style
                                                   scale:1.0];
}

static void RDLDrawBorders(NSRect r, RDLStyle *s) {
  [RDLBorderPainter drawBorderOfStyle:s inRect:r scale:1];
}

// The text system has no overline attribute.
static void RDLDrawOverlines(NSAttributedString *text, NSRect rect, NSColor *color) {
  if ([text length] == 0)
    return;
  NSTextStorage *storage = [[NSTextStorage alloc] initWithAttributedString:text];
  NSLayoutManager *layout = [[NSLayoutManager alloc] init];
  NSTextContainer *container =
      [[NSTextContainer alloc] initWithContainerSize:NSMakeSize(NSWidth(rect), CGFLOAT_MAX)];
  [container setLineFragmentPadding:0];
  [layout addTextContainer:container];
  [storage addLayoutManager:layout];
  NSUInteger glyphs = [layout numberOfGlyphs];
  NSUInteger index = 0;
  [color set];
  while (index < glyphs) {
    NSRange line = NSMakeRange(0, 0);
    NSRect used = [layout lineFragmentUsedRectForGlyphAtIndex:index effectiveRange:&line];
    if (line.length == 0)
      break;
    if (NSWidth(used) > 0) {
      NSBezierPath *p = [NSBezierPath bezierPath];
      CGFloat y = NSMinY(rect) + NSMinY(used) + 0.5;
      [p moveToPoint:NSMakePoint(NSMinX(rect) + NSMinX(used), y)];
      [p lineToPoint:NSMakePoint(NSMinX(rect) + NSMaxX(used), y)];
      [p setLineWidth:1];
      [p stroke];
    }
    if (NSMaxRange(line) <= index)
      break;
    index = NSMaxRange(line);
  }
}

// The spec's default is to tile.
static void RDLDrawBackgroundImage(NSRect r, RDLLaidOutItem *it) {
  NSImage *img = nil;
  if ([it.backgroundImageData length]) {
    img = [[NSImage alloc] initWithData:it.backgroundImageData];
  } else if ([it.backgroundImageSrc length]) {
    NSURL *u = [NSURL URLWithString:it.backgroundImageSrc];
    if (u.isFileURL || [it.backgroundImageSrc hasPrefix:@"/"])
      img = [[NSImage alloc] initWithContentsOfFile:u.isFileURL ? u.path : it.backgroundImageSrc];
  }
  NSSize size = img.size;
  if (img == nil || size.width <= 0 || size.height <= 0 || NSWidth(r) <= 0 || NSHeight(r) <= 0)
    return;
  RDLBackgroundRepeat repeat = it.backgroundRepeat != RDLBackgroundRepeatUnspecified
                                   ? it.backgroundRepeat
                                   : RDLBackgroundRepeatRepeat;
  [NSGraphicsContext saveGraphicsState];
  NSRectClip(r);
  if (repeat == RDLBackgroundRepeatFit) {
    [img drawInRect:r fromRect:NSZeroRect operation:NSCompositeSourceOver fraction:1.0
        respectFlipped:YES hints:nil];
  } else {
    // Flipped: the top is the smaller y.
    RDLBackgroundPosition pos =
        repeat == RDLBackgroundRepeatClip ? RDLBackgroundPositionTopLeft : it.backgroundPosition;
    CGFloat x = NSMinX(r), y = NSMinY(r);
    if (pos == RDLBackgroundPositionTop || pos == RDLBackgroundPositionCenter ||
        pos == RDLBackgroundPositionBottom)
      x = NSMidX(r) - size.width / 2;
    else if (pos == RDLBackgroundPositionTopRight || pos == RDLBackgroundPositionRight ||
             pos == RDLBackgroundPositionBottomRight)
      x = NSMaxX(r) - size.width;
    if (pos == RDLBackgroundPositionLeft || pos == RDLBackgroundPositionCenter ||
        pos == RDLBackgroundPositionRight)
      y = NSMidY(r) - size.height / 2;
    else if (pos == RDLBackgroundPositionBottomLeft || pos == RDLBackgroundPositionBottom ||
             pos == RDLBackgroundPositionBottomRight)
      y = NSMaxY(r) - size.height;
    BOOL tileX = repeat == RDLBackgroundRepeatRepeat || repeat == RDLBackgroundRepeatRepeatX;
    BOOL tileY = repeat == RDLBackgroundRepeatRepeat || repeat == RDLBackgroundRepeatRepeatY;
    NSInteger cols = tileX ? (NSInteger)ceil(NSWidth(r) / size.width) : 1;
    NSInteger rows = tileY ? (NSInteger)ceil(NSHeight(r) / size.height) : 1;
    if (cols * rows > 4096) {
      // A pattern rather than thousands of draws.
      [[NSColor colorWithPatternImage:img] set];
      NSRectFill(r);
    } else {
      CGFloat ox = tileX ? NSMinX(r) : x, oy = tileY ? NSMinY(r) : y;
      for (NSInteger row = 0; row < rows; row++)
        for (NSInteger col = 0; col < cols; col++)
          [img drawInRect:NSMakeRect(ox + col * size.width, oy + row * size.height, size.width,
                                     size.height)
                 fromRect:NSZeroRect
                operation:NSCompositeSourceOver
                 fraction:1.0
           respectFlipped:YES
                    hints:nil];
    }
  }
  [NSGraphicsContext restoreGraphicsState];
}

// Flipped, so a positive angle runs downward. NO when the style asks for no gradient.
static BOOL RDLFillGradient(NSRect r, RDLStyle *s) {
  RDLGradientType type = s.backgroundGradientType;
  if (type == RDLGradientTypeUnspecified || type == RDLGradientTypeNone ||
      RDLColorIsTransparent(s.backgroundGradientEndColor))
    return NO;
  NSColor *start = RDLColorIsTransparent(s.backgroundColor) ? [NSColor clearColor]
                                                            : RDLColorFromHex(s.backgroundColor);
  NSColor *end = RDLColorFromHex(s.backgroundGradientEndColor);
  NSGradient *two = [[NSGradient alloc] initWithStartingColor:start endingColor:end];
  NSGradient *banded = [[NSGradient alloc] initWithColors:@[ start, end, start ]];
  switch (type) {
  case RDLGradientTypeLeftRight:
    [two drawInRect:r angle:0];
    break;
  case RDLGradientTypeTopBottom:
    [two drawInRect:r angle:90];
    break;
  case RDLGradientTypeDiagonalLeft:
    [two drawInRect:r angle:45];
    break;
  case RDLGradientTypeDiagonalRight:
    [two drawInRect:r angle:135];
    break;
  case RDLGradientTypeHorizontalCenter:
    [banded drawInRect:r angle:90];
    break;
  case RDLGradientTypeVerticalCenter:
    [banded drawInRect:r angle:0];
    break;
  case RDLGradientTypeCenter:
  default:
    [[[NSGradient alloc] initWithStartingColor:end endingColor:start] drawInRect:r
                                                          relativeCenterPosition:NSZeroPoint];
    break;
  }
  return YES;
}

static void RDLFillBackground(NSRect r, RDLStyle *s) {
  if (RDLFillGradient(r, s))
    return;
  NSString *bg = s.backgroundColor;
  if (!RDLColorIsTransparent(bg)) {
    [RDLColorFromHex(bg) set];
    NSRectFill(r);
  }
}

@implementation RDLView

- (instancetype)initWithFrame:(NSRect)frameRect {
  self = [super initWithFrame:frameRect];
  if (self) {
    _pageIndex = 0;
  }
  return self;
}

- (BOOL)isFlipped {
  return YES;
}

- (BOOL)isOpaque {
  return YES;
}

- (void)sizeToPages {
  CGFloat w = kRDLEmptyPageWidth * RDLPointsPerInch;
  CGFloat h = 0;
  for (RDLLaidOutPage *p in self.pages) {
    w = MAX(w, p.width * RDLPointsPerInch);
    h += p.height * RDLPointsPerInch + kPageGap;
  }
  if (h < RDLPointsPerInch)
    h = kRDLEmptyPageHeight * RDLPointsPerInch;
  [self setFrameSize:NSMakeSize(w, MAX(h - kPageGap, RDLPointsPerInch))];
}

- (void)applyPages:(NSArray<RDLLaidOutPage *> *)pages {
  self.pages = pages;
  [self sizeToPages];
  [self setNeedsDisplay:YES];
}

- (void)reloadLayout {
  if (self.report == nil) {
    [self sizeToPages];
    [self setNeedsDisplay:YES];
    return;
  }
  // The preview is what SSRS's own viewer is: interactive, rendered as RPL.
  RDLRenderEnvironment *environment = [[RDLRenderEnvironment alloc] init];
  environment.renderFormat = RDLRenderFormatPreview;
  environment.documentBinder = self.documentBinder;
  environment.userLanguage = self.userLanguage;
  [self applyPages:[RDLLayoutEngine pagesForReport:self.report paramValues:self.paramValues environment:environment]];
}

- (void)drawPage:(RDLLaidOutPage *)page atY:(CGFloat)originY {
  NSRect paper = NSMakeRect(0, originY, page.width * RDLPointsPerInch, page.height * RDLPointsPerInch);
  [RDLColorFromHex(@"#f6f1e8") set];
  NSRectFill(paper);
  [RDL_COLOR(0.7, 0.7, 0.7, 1) set];
  NSFrameRect(paper);
  [self drawItemsOfPage:page atY:originY];
}

// No paper tint or frame: print and PDF draw only this.
- (void)drawItemsOfPage:(RDLLaidOutPage *)page atY:(CGFloat)originY {
  NSRect band = NSMakeRect(0, originY + page.bodyTop * RDLPointsPerInch, page.width * RDLPointsPerInch,
                           (page.bodyBottom - page.bodyTop) * RDLPointsPerInch);
  for (RDLLaidOutItem *it in page.items) {
    NSRect r = NSMakeRect(it.x * RDLPointsPerInch, originY + it.y * RDLPointsPerInch, it.w * RDLPointsPerInch, it.h * RDLPointsPerInch);
    // Cut at the body band rather than drawn over the footer.
    BOOL clip = it.region == RDLLaidOutRegionBody &&
                (it.y < page.bodyTop || it.y + it.h > page.bodyBottom);
    NSRect clipRect = band;
    if (it.inPiece) {
      clipRect = NSMakeRect(0, originY + it.pieceTop * RDLPointsPerInch, page.width * RDLPointsPerInch,
                            (it.pieceBottom - it.pieceTop) * RDLPointsPerInch);
      clip = it.y < it.pieceTop || it.y + it.h > it.pieceBottom;
    }
    if (clip) {
      [NSGraphicsContext saveGraphicsState];
      NSRectClip(clipRect);
    }
    [self drawItem:it inRect:r cutTo:clip ? clipRect : NSZeroRect];
    if (clip)
      [NSGraphicsContext restoreGraphicsState];
  }
}

// A non-empty `cut` also leaves out text lines outside it rather than drawing them hidden.
- (void)drawItem:(RDLLaidOutItem *)it inRect:(NSRect)r cutTo:(NSRect)cut {
  if ([it isKindOfClass:[RDLLaidOutLine class]]) {
    [RDLLinePainter drawLineOfStyle:it.style inRect:r width:it.w height:it.h scale:1.0];
    return;
  }
  if ([it isKindOfClass:[RDLLaidOutRectangle class]]) {
    RDLFillBackground(r, it.style);
    RDLDrawBackgroundImage(r, it);
    RDLDrawBorders(r, it.style);
    return;
  }
  if ([it isKindOfClass:[RDLLaidOutImage class]]) {
    RDLLaidOutImage *img0 = (RDLLaidOutImage *)it;
    RDLFillBackground(r, it.style);
    RDLDrawBackgroundImage(r, it);
    NSImage *img = nil;
    if ([img0.imageData length])
      img = [[NSImage alloc] initWithData:img0.imageData];
    else if ([img0.imageSrc length]) {
      NSURL *u = [NSURL URLWithString:img0.imageSrc];
      if (u.isFileURL || [img0.imageSrc hasPrefix:@"/"])
        img = [[NSImage alloc] initWithContentsOfFile:u.isFileURL ? u.path : img0.imageSrc];
    }
    if (img) {
      NSRect dst = r;
      NSSize sz = img.size;
      // AutoSize has already sized the box to the image, so it fills it as Fit does.
      RDLImageSizing sizing = img0.sizing != RDLImageSizingUnspecified ? img0.sizing : RDLImageSizingAutoSize;
      if (sizing == RDLImageSizingFitProportional && sz.width > 0 && sz.height > 0) {
        CGFloat scale = MIN(NSWidth(r) / sz.width, NSHeight(r) / sz.height);
        dst.size = NSMakeSize(sz.width * scale, sz.height * scale);
      } else if (sizing == RDLImageSizingClip) {
        dst.size = img0.naturalWidth > 0 ? NSMakeSize(img0.naturalWidth * RDLPointsPerInch, img0.naturalHeight * RDLPointsPerInch) : sz;
      }
      [NSGraphicsContext saveGraphicsState];
      NSRectClip(r);
      [img drawInRect:dst
             fromRect:NSZeroRect
            operation:NSCompositeSourceOver
             fraction:1.0
       respectFlipped:YES
                hints:nil];
      [NSGraphicsContext restoreGraphicsState];
    }
    RDLDrawBorders(r, it.style);
    return;
  }
  if ([it isKindOfClass:[RDLLaidOutBarcode class]]) {
    RDLFillBackground(r, it.style);
    RDLDrawBackgroundImage(r, it);
    NSPoint corner = NSMakePoint(NSMinX(r) - it.x * RDLPointsPerInch, NSMinY(r) - it.y * RDLPointsPerInch);
    [RDLBarcodePainter fillRects:[(RDLLaidOutBarcode *)it darkRects]
                           scale:RDLPointsPerInch
                              at:corner
                           color:it.style.color];
    RDLDrawBorders(r, it.style);
    return;
  }
  if ([it isKindOfClass:[RDLLaidOutChart class]]) {
    RDLFillBackground(r, it.style);
    RDLDrawBackgroundImage(r, it);
    [RDLChartRenderer drawChart:(RDLLaidOutChart *)it inRect:r cutTo:cut];
    RDLDrawBorders(r, it.style);
    return;
  }
  RDLFillBackground(r, it.style);
  RDLDrawBackgroundImage(r, it);
  NSRect box = r;
  // Vertical turns right (top to bottom), Rotate270 left; flipped, so a positive angle turns right.
  BOOL turned = it.style.writingMode == RDLWritingModeVertical ||
                it.style.writingMode == RDLWritingModeRotate270;
  if (turned) {
    [NSGraphicsContext saveGraphicsState];
    NSAffineTransform *turn = [NSAffineTransform transform];
    [turn translateXBy:NSMidX(box) yBy:NSMidY(box)];
    [turn rotateByDegrees:it.style.writingMode == RDLWritingModeVertical ? 90 : -90];
    [turn concat];
    r = NSMakeRect(-NSHeight(box) / 2, -NSWidth(box) / 2, NSHeight(box), NSWidth(box));
  }
  NSDictionary *attrs = RDLViewAttrs(it.style, RDLTextAlignUnspecified);
  NSRect textRect = r;
  CGFloat padL = RDLViewPt(it.style.paddingLeft, 0);
  CGFloat padR = RDLViewPt(it.style.paddingRight, 0);
  CGFloat padT = RDLViewPt(it.style.paddingTop, 0);
  CGFloat padB = RDLViewPt(it.style.paddingBottom, 0);
  textRect.origin.x += padL;
  textRect.origin.y += padT;
  textRect.size.width -= padL + padR;
  textRect.size.height -= padT + padB;
  RDLLaidOutTextbox *tb = (RDLLaidOutTextbox *)it;
  NSAttributedString *rich = [tb.spans count] ? RDLSpansAttributed(tb) : nil;
  NSString *text = tb.text ?: @"";
  RDLVerticalAlign va = it.style.verticalAlign;
  if (va == RDLVerticalAlignMiddle || va == RDLVerticalAlignBottom) {
    NSRect used =
        rich ? [rich boundingRectWithSize:NSMakeSize(NSWidth(textRect), CGFLOAT_MAX)
                                  options:NSStringDrawingUsesLineFragmentOrigin]
             : [text boundingRectWithSize:NSMakeSize(NSWidth(textRect), CGFLOAT_MAX)
                                  options:NSStringDrawingUsesLineFragmentOrigin
                               attributes:attrs];
    CGFloat dy = NSHeight(textRect) - NSHeight(used);
    if (dy > 0)
      textRect.origin.y += va == RDLVerticalAlignMiddle ? dy / 2 : dy;
  }
  // The page's cut turned back into the text's coordinates.
  NSRect seen = r;
  if (!NSIsEmptyRect(cut)) {
    NSRect pageCut = cut;
    if (turned) {
      NSAffineTransform *back = [NSAffineTransform transform];
      [back translateXBy:NSMidX(box) yBy:NSMidY(box)];
      [back rotateByDegrees:it.style.writingMode == RDLWritingModeVertical ? 90 : -90];
      [back invert];
      pageCut = RDLTurnedRect(back, cut);
    }
    seen = NSIntersectionRect(r, pageCut);
  }
  [RDLTextAttributes drawText:rich ?: [[NSAttributedString alloc] initWithString:text attributes:attrs]
                   inTextRect:textRect
                    clippedTo:seen];
  if (it.style.textDecoration == RDLTextDecorationOverline)
    RDLDrawOverlines(rich ?: [[NSAttributedString alloc] initWithString:text attributes:attrs], textRect,
                     RDLColorFromHex(it.style.color));
  if (turned)
    [NSGraphicsContext restoreGraphicsState];
  RDLDrawBorders(box, it.style);
}

- (void)drawRect:(NSRect)dirtyRect {
  RDL_UNUSED(dirtyRect);
  [RDL_COLOR(0.18, 0.18, 0.18, 1) set];
  NSRectFill(self.bounds);
  if ([self.pages count] == 0)
    [self reloadLayout];
  CGFloat y = 0;
  for (RDLLaidOutPage *page in self.pages) {
    [self drawPage:page atY:y];
    y += page.height * RDLPointsPerInch + kPageGap;
  }
}

- (NSRect)rectOfPageAtIndex:(NSUInteger)index {
  CGFloat y = 0;
  for (NSUInteger i = 0; i < [self.pages count]; i++) {
    RDLLaidOutPage *page = self.pages[i];
    NSRect r = NSMakeRect(0, y, page.width * RDLPointsPerInch, page.height * RDLPointsPerInch);
    if (i == index)
      return r;
    y += page.height * RDLPointsPerInch + kPageGap;
  }
  return NSZeroRect;
}

- (NSUInteger)indexOfPageAtY:(CGFloat)y {
  CGFloat bottom = 0;
  for (NSUInteger i = 0; i < [self.pages count]; i++) {
    bottom += [self.pages[i] height] * RDLPointsPerInch + kPageGap;
    if (y < bottom)
      return i;
  }
  return [self.pages count] ? [self.pages count] - 1 : 0;
}

// Shared by PDF export and printing, so both are the same document.
- (RDLPrintView *)printViewWithInfo:(NSPrintInfo **)outInfo fromInfo:(NSPrintInfo *)given {
  if ([self.pages count] == 0)
    [self reloadLayout];
  RDLPrintView *printView = [[RDLPrintView alloc] initWithFrame:NSZeroRect];
  printView.pages = self.pages;
  [printView sizeToPages];

  // Built rather than copied: -copy on NSPrintInfo is not promised on both platforms.
  NSPrintInfo *info = [[NSPrintInfo alloc]
      initWithDictionary:given ? [given dictionary] : @{}];
  RDLLaidOutPage *first = [self.pages firstObject];
  if (first)
    [info setPaperSize:NSMakeSize(first.width * RDLPointsPerInch, first.height * RDLPointsPerInch)];
  // The report's margins are already in the item positions.
  [info setLeftMargin:0];
  [info setRightMargin:0];
  [info setTopMargin:0];
  [info setBottomMargin:0];
  if (outInfo)
    *outInfo = info;
  return printView;
}

// +PDFOperationWithView:... never asks -knowsPageRange:, so pages come from a print operation saved to a file.
- (NSData *)PDFData {
  // GNUstep's print machinery hangs without an application object (Patches/gnustep-pdf-hangs-headless.md).
  RDLPrepareTextSystem();
  NSPrintInfo *info = nil;
  RDLPrintView *printView = [self printViewWithInfo:&info fromInfo:nil];
  // Named here: the view's own name asks the document controller, which on
  // GNUstep has the workspace look for the installed applications. A server
  // that makes a PDF has none, nor the tool that looks for them.
  printView.jobTitle = @"RDLKit";
  NSString *path = [NSTemporaryDirectory()
      stringByAppendingPathComponent:[NSString stringWithFormat:@"RDLKit-%@.pdf",
                                                                [[NSUUID UUID] UUIDString]]];
  [info setJobDisposition:NSPrintSaveJob];
#if defined(GNUSTEP)
  // GNUstep names the destination as a path, and has no NSPrintJobSavingURL.
  [[info dictionary] setObject:path forKey:NSPrintSavePath];
#else
  [[info dictionary] setObject:[NSURL fileURLWithPath:path] forKey:NSPrintJobSavingURL];
#endif
  NSPrintOperation *op = [NSPrintOperation printOperationWithView:printView printInfo:info];
  [op setShowsPrintPanel:NO];
  [op setShowsProgressPanel:NO];
  [op runOperation];
  NSData *data = [NSData dataWithContentsOfFile:path];
  [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
  return data ?: [NSData data];
}

- (NSPrintOperation *)printOperationWithPrintInfo:(NSPrintInfo *)info {
  NSPrintInfo *settings = nil;
  RDLPrintView *printView = [self printViewWithInfo:&settings fromInfo:info];
  return [NSPrintOperation printOperationWithView:printView printInfo:settings];
}

@end

@implementation RDLPrintView

- (NSString *)printJobTitle {
  return self.jobTitle ?: [super printJobTitle];
}

// Stacked with no gaps: every point belongs to some page.
- (void)sizeToPages {
  CGFloat w = kRDLEmptyPageWidth * RDLPointsPerInch;
  CGFloat h = 0;
  for (RDLLaidOutPage *p in self.pages) {
    w = MAX(w, p.width * RDLPointsPerInch);
    h += p.height * RDLPointsPerInch;
  }
  [self setFrameSize:NSMakeSize(w, MAX(h, RDLPointsPerInch))];
}

// At the sheet's corner: AppKit would centre it within the printer's reach, which moves with the printer.
- (NSPoint)locationOfPrintRect:(NSRect)rect {
  RDL_UNUSED(rect);
  return NSZeroPoint;
}

- (BOOL)knowsPageRange:(NSRange *)range {
  range->location = 1;
  range->length = MAX((NSUInteger)[self.pages count], (NSUInteger)1);
  return YES;
}

- (NSRect)rectForPage:(NSInteger)page {
  CGFloat y = 0;
  NSInteger index = 1;
  for (RDLLaidOutPage *p in self.pages) {
    NSRect r = NSMakeRect(0, y, p.width * RDLPointsPerInch, p.height * RDLPointsPerInch);
    if (index == page)
      return r;
    y += p.height * RDLPointsPerInch;
    index++;
  }
  return self.bounds;
}

- (void)drawRect:(NSRect)dirtyRect {
  [[NSColor whiteColor] set];
  NSRectFill(dirtyRect);
  CGFloat y = 0;
  for (RDLLaidOutPage *page in self.pages) {
    NSRect r = NSMakeRect(0, y, page.width * RDLPointsPerInch, page.height * RDLPointsPerInch);
    if (NSIntersectsRect(r, dirtyRect))
      [self drawItemsOfPage:page atY:y];
    y += page.height * RDLPointsPerInch;
  }
}

@end
