#import "RDLCanvasRenderer.h"
#import "RDLSelection.h"
#import "RDLItemFactory.h"
#import "RDLPageGeometry.h"
#import "RDLEditingContext.h"
#import "RDLCompatibility.h"
#import "RDLBorderPainter.h"
#import "RDLLinePainter.h"

@implementation RDLCanvasOverlay
- (instancetype)init {
  self = [super init];
  if (self)
    _dragColumnTarget = -1;
  return self;
}
@end

// Tablix handle marks at 100% zoom.
static const CGFloat kRDLHandleInset = 3.0;
static const CGFloat kRDLHandleTick = 4.0;
static const CGFloat kRDLHandleGripStep = 3.0;
static const CGFloat kRDLBracketLabelSize = 8.0;
static const CGFloat kRDLBracketLabelGap = 2.0;

// Inset on top of the style's Padding so a border doesn't sit on the first glyph.
static const CGFloat kRDLTextInsetX = 2.0;
static const CGFloat kRDLTextInsetY = 1.0;

// In model points.
static CGFloat RDLCanvasPadding(RDLLength *length) {
  return [length inches] * RDLPointsPerInch;
}

// Text is laid out at real size in model space; the view transform scales it.
static NSAttributedString *RDLAttributedText(NSString *text, RDLStyle *style) {
  return [RDLTextAttributes attributedStringForText:text style:style scale:1.0];
}

// `text`, cut short with an ellipsis where it would run past `length`.
static NSString *RDLTextFittingLength(NSString *text, NSDictionary *attrs, CGFloat length) {
  if ([text sizeWithAttributes:attrs].width <= length)
    return text;
  NSString *ellipsis = @"\u2026";
  for (NSUInteger keep = [text length]; keep > 0; keep--) {
    NSString *cut = [[text substringToIndex:keep - 1] stringByAppendingString:ellipsis];
    if ([cut sizeWithAttributes:attrs].width <= length)
      return cut;
  }
  return ellipsis;
}

@implementation RDLCanvasRenderer {
  RDLEditingContext *_ctx;
  RDLPageGeometry *_geometry;
  RDLCanvasOverlay *_overlay;
}

- (instancetype)initWithContext:(RDLEditingContext *)context {
  self = [super init];
  if (self)
    _ctx = context;
  return self;
}

- (BOOL)tablixIsActive:(RDLTablix *)tablix {
  return tablix != nil && tablix == [_ctx engagedTablix];
}

// Report Builder's row and column handles, drawn as raised cells.
- (void)drawTablixHandleBand:(RDLTablix *)tablix
                      inRect:(NSRect)r
                      active:(BOOL)active
                    selected:(BOOL)selected {
  NSRect band = RDLTablixHandleRect(r);
  CGFloat thickness = RDLTablixHandleBand;
  CGFloat inset = kRDLHandleInset;
  CGFloat tick = kRDLHandleTick;
  CGFloat line = 1.0;
  NSColor *fill = selected ? [NSColor colorWithCalibratedRed:0.55 green:0.66 blue:0.85 alpha:1.0]
                           : (active ? [NSColor colorWithCalibratedWhite:0.74 alpha:1.0]
                                     : [NSColor colorWithCalibratedWhite:0.84 alpha:1.0]);
  NSColor *edge = selected ? [NSColor colorWithCalibratedRed:0.24 green:0.36 blue:0.60 alpha:1.0]
                           : [NSColor colorWithCalibratedWhite:0.45 alpha:1.0];
  NSColor *highlight = [NSColor colorWithCalibratedWhite:1.0 alpha:0.55];

  void (^handle)(NSRect) = ^(NSRect box) {
    [fill set];
    NSRectFill(box);
    [highlight set];
    NSRectFill(NSMakeRect(NSMinX(box), NSMinY(box), NSWidth(box), line));
    [edge set];
    NSFrameRectWithWidth(box, line);
  };

  handle(NSMakeRect(NSMinX(band), NSMinY(band), thickness, thickness));

  // Grouped rows/columns get a bracket rather than a grip: their place is the group nesting, not a drag.
  void (^bracket)(NSRect, BOOL) = ^(NSRect box, BOOL horizontal) {
    [edge set];
    NSRect bar = horizontal ? NSMakeRect(NSMinX(box) + inset, NSMidY(box) - line,
                                         MAX(NSWidth(box) - 2 * inset, line), line)
                            : NSMakeRect(NSMidX(box) - line, NSMinY(box) + inset, line,
                                         MAX(NSHeight(box) - 2 * inset, line));
    NSRectFill(bar);
    NSRectFill(horizontal ? NSMakeRect(NSMinX(bar), NSMinY(box) + inset, line, tick)
                          : NSMakeRect(NSMinX(box) + inset, NSMinY(bar), tick, line));
    NSRectFill(horizontal ? NSMakeRect(NSMaxX(bar) - line, NSMinY(box) + inset, line, tick)
                          : NSMakeRect(NSMinX(box) + inset, NSMaxY(bar) - line, tick, line));
  };
  void (^grip)(NSRect) = ^(NSRect box) {
    [edge set];
    CGFloat mid = NSMidX(box);
    CGFloat step = kRDLHandleGripStep;
    for (CGFloat g = -step; g <= step; g += step)
      NSRectFill(NSMakeRect(mid + g, NSMinY(box) + inset, line,
                            MAX(NSHeight(box) - 2 * inset, line)));
  };

  CGFloat x = NSMinX(r);
  NSUInteger columns = [RDLTablixGeometry columnCountOf:tablix];
  NSUInteger headerColumns = [RDLTablixGeometry headerColumnCountOf:tablix];
  for (NSUInteger c = 0; c < columns; c++) {
    CGFloat w = [RDLTablixGeometry widthOfBodyColumn:c of:tablix];
    NSRect box = NSMakeRect(x, NSMinY(band), w, thickness);
    handle(box);
    if (c < headerColumns)
      bracket(box, YES);
    else if ([RDLTablixGeometry tablix:tablix columnIsMovable:c])
      grip(box);
    x += w;
  }

  CGFloat y = NSMinY(r);
  NSUInteger rows = [RDLTablixGeometry rowCountOf:tablix];
  NSUInteger headerRows = [RDLTablixGeometry headerRowCountOf:tablix];
  for (NSUInteger i = 0; i < rows; i++) {
    CGFloat h = [RDLTablixGeometry heightOfRow:i of:tablix];
    NSRect box = NSMakeRect(NSMinX(band), y, thickness, h);
    handle(box);
    if (i < headerRows)
      bracket(box, NO);
    y += h;
  }

  if (_overlay.dragTablix == tablix && _overlay.dragColumnTarget >= 0) {
    CGFloat marker = NSMinX(r);
    for (NSInteger c = 0; c < _overlay.dragColumnTarget; c++)
      marker += [RDLTablixGeometry widthOfBodyColumn:(NSUInteger)c of:tablix];
    [[NSColor colorWithCalibratedRed:0.24 green:0.36 blue:0.60 alpha:1.0] set];
    NSRectFill(NSMakeRect(marker - line, NSMinY(band), 2 * line, NSHeight(band)));
  }
}

- (void)drawTablix:(RDLTablix *)it inRect:(NSRect)r {
  NSUInteger rows = [RDLTablixGeometry rowCountOf:it];
  NSUInteger cols = [RDLTablixGeometry columnCountOf:it];

  if (rows > 0) {
    NSRect header = [RDLTablixGeometry cellRectOf:it itemRect:r row:0 column:0];
    [RDLColorFromHex(@"#ece6d8") set];
    NSRectFill(NSMakeRect(NSMinX(r), NSMinY(r), NSWidth(r), MIN(NSHeight(header), NSHeight(r))));
  }

  if (_overlay.hoverTablix == it && _overlay.hoverRow >= 0 && _overlay.hoverColumn >= 0 &&
      _overlay.editingItem == nil) {
    NSRect cell = [RDLTablixGeometry mergedCellRectOf:it
                                             itemRect:r
                                                  row:(NSUInteger)_overlay.hoverRow
                                               column:(NSUInteger)_overlay.hoverColumn];
    [[NSColor colorWithCalibratedRed:0.55 green:0.62 blue:0.85 alpha:0.18] set];
    NSRectFillUsingOperation(cell, NSCompositeSourceOver);
  }

  for (NSUInteger row = 0; row < rows; row++) {
    for (NSUInteger col = 0; col < cols; col++) {
      // A merged cell is drawn once across the places it covers.
      if ([RDLTablixGeometry tablix:it isCoveredAtRow:row column:col])
        continue;
      NSRect cell = [RDLTablixGeometry mergedCellRectOf:it itemRect:r row:row column:col];
      RDLItem *content = [RDLTablixGeometry itemOf:it inRow:row column:col];
      BOOL editing = _overlay.editingItem == content && content != nil;
      if (content != nil && !editing)
        [self drawItem:content inRect:cell];
    }
  }

  RDLSelection *selection = _ctx.selection;
  if (selection.scope == RDLSelectionScopeTablixCell && selection.tablix == it &&
      selection.cellRow >= 0 && selection.cellColumn >= 0) {
    NSRect cell = [RDLTablixGeometry mergedCellRectOf:it
                                             itemRect:r
                                                  row:(NSUInteger)selection.cellRow
                                               column:(NSUInteger)selection.cellColumn];
    [[NSColor colorWithCalibratedRed:0.1 green:0.1 blue:0.09 alpha:1] set];
    NSFrameRect(NSInsetRect(cell, 1, 1));
  }

  // Grid last, so cell backgrounds don't paint over the lines.
  [[NSColor colorWithCalibratedWhite:0.72 alpha:1] set];
  CGFloat gridBottom = NSMinY(r);
  for (NSUInteger row = 0; row < rows; row++)
    gridBottom = NSMaxY([RDLTablixGeometry cellRectOf:it itemRect:r row:row column:0]);
  for (NSUInteger row = 0; row < rows; row++) {
    for (NSUInteger col = 0; col < cols; col++) {
      NSRect cell = [RDLTablixGeometry cellRectOf:it itemRect:r row:row column:col];
      if (row == 0 || ![RDLTablixGeometry tablix:it
                                  isOneCellAtRow:row - 1
                                          column:col
                                          andRow:row
                                          column:col])
        NSRectFill(NSMakeRect(NSMinX(cell), NSMinY(cell), NSWidth(cell), 1));
      if (col == 0 || ![RDLTablixGeometry tablix:it
                                  isOneCellAtRow:row
                                          column:col - 1
                                          andRow:row
                                          column:col])
        NSRectFill(NSMakeRect(NSMinX(cell), NSMinY(cell), 1, NSHeight(cell)));
    }
  }
  NSRectFill(NSMakeRect(NSMinX(r), gridBottom, NSWidth(r), 1));
  NSRectFill(NSMakeRect(NSMaxX(r) - 1, NSMinY(r), 1, gridBottom - NSMinY(r)));
}

- (void)drawGeometry:(RDLPageGeometry *)geo
             overlay:(RDLCanvasOverlay *)overlay
              bounds:(NSRect)bounds {
  _overlay = overlay;
  _geometry = geo;
  RDLReport *r = _ctx.report;
  CGFloat scale = RDLPointsPerInch;
  // Filled before the transform so it covers the visible canvas at any zoom.
  [[NSColor colorWithCalibratedWhite:0.11 alpha:1] set];
  NSRectFill(bounds);
  [[NSGraphicsContext currentContext] saveGraphicsState];
  [RDLCanvasViewTransform(_ctx.zoom) concat];
  NSRect paper = geo.paperRect;
  [RDLColorFromHex(@"#f6f1e8") set];
  NSRectFill(paper);
  NSFrameRect(paper);

  CGFloat ml = r.page.leftMargin * scale;
  CGFloat mt = r.page.topMargin * scale;
  CGFloat mr = r.page.rightMargin * scale;
  CGFloat mb = r.page.bottomMargin * scale;
  [[NSColor colorWithCalibratedWhite:0.86 alpha:0.45] set];
  NSRectFill(NSMakeRect(NSMinX(paper), NSMinY(paper), NSWidth(paper), mt));
  NSRectFill(NSMakeRect(NSMinX(paper), NSMaxY(paper) - mb, NSWidth(paper), mb));
  NSRectFill(NSMakeRect(NSMinX(paper), NSMinY(paper) + mt, ml, NSHeight(paper) - mt - mb));
  NSRectFill(NSMakeRect(NSMaxX(paper) - mr, NSMinY(paper) + mt, mr, NSHeight(paper) - mt - mb));

  NSDictionary *labelAttr = @{
    NSFontAttributeName : [NSFont userFontOfSize:9],
    NSForegroundColorAttributeName : [NSColor colorWithCalibratedWhite:0.4 alpha:1]
  };
  for (RDLBandFrame *bf in geo.bandFrames) {
    NSRect br = bf.frame;
    if (_ctx.showsGrid) {
      [[NSColor colorWithCalibratedWhite:0.1 alpha:0.08] set];
      CGFloat step = 0.25 * scale;
      for (CGFloat gx = NSMinX(br); gx < NSMaxX(br); gx += step)
        NSFrameRect(NSMakeRect(gx, NSMinY(br), 1, NSHeight(br)));
      for (CGFloat gy = NSMinY(br); gy < NSMaxY(br); gy += step)
        NSFrameRect(NSMakeRect(NSMinX(br), gy, NSWidth(br), 1));
    }
    [[NSColor colorWithCalibratedWhite:0.55 alpha:1] set];
    NSFrameRect(br);

    // A band's name stays beside it: a short page header's ran down into the body's.
    CGFloat labelLength = [bf labelLength];
    if (labelLength > 0) {
      [[NSGraphicsContext currentContext] saveGraphicsState];
      NSAffineTransform *xf = [NSAffineTransform transform];
      [xf translateXBy:NSMinX(br) - 12 yBy:NSMinY(br) + RDLBandLabelInset];
      [xf rotateByDegrees:90];
      [xf concat];
      [RDLTextFittingLength([RDLItemFactory titleForBandKey:bf.bandKey], labelAttr, labelLength)
          drawAtPoint:NSZeroPoint
       withAttributes:labelAttr];
      [[NSGraphicsContext currentContext] restoreGraphicsState];
    }

    for (RDLItem *it in RDLItemsInPaintOrder(bf.band.items))
      [self drawItem:it origin:NSMakePoint(NSMinX(br), NSMinY(br))];
  }
  for (NSValue *guide in overlay.guides) {
    [[NSColor colorWithCalibratedRed:0.85 green:0.30 blue:0.45 alpha:0.9] set];
    NSRect line = [guide rectValue];
    NSRectFill(NSMakeRect(NSMinX(line), NSMinY(line), MAX(NSWidth(line), 1), MAX(NSHeight(line), 1)));
  }
  if (!NSIsEmptyRect(overlay.marqueeRect)) {
    [[NSColor colorWithCalibratedRed:0.24 green:0.36 blue:0.60 alpha:0.15] set];
    NSRectFillUsingOperation(overlay.marqueeRect, NSCompositeSourceOver);
    [[NSColor colorWithCalibratedRed:0.24 green:0.36 blue:0.60 alpha:0.9] set];
    NSFrameRect(overlay.marqueeRect);
  }
  [[NSGraphicsContext currentContext] restoreGraphicsState];
}

// Report Builder's group brackets, for the selected tablix only. Placement is RDLPageGeometry's.
static void RDLDrawGroupBrackets(RDLTablix *tablix, NSRect r) {
  NSArray<NSString *> *rows = [RDLTablixGeometry groupBracketLabelsOf:tablix axis:RDLTablixAxisRows];
  NSArray<NSString *> *cols = [RDLTablixGeometry groupBracketLabelsOf:tablix axis:RDLTablixAxisColumns];
  if ([rows count] == 0 && [cols count] == 0)
    return;
  CGFloat line = 1.0;
  CGFloat gap = kRDLBracketLabelGap;
  NSColor *ink = [NSColor colorWithCalibratedRed:0.36 green:0.49 blue:0.72 alpha:0.85];
  NSDictionary *attrs = @{
    NSFontAttributeName : [NSFont boldSystemFontOfSize:kRDLBracketLabelSize],
    NSForegroundColorAttributeName : ink,
  };
  [ink set];

  NSArray<NSValue *> *rowBrackets = [RDLPageGeometry rowGroupBracketsForCount:[rows count]
                                                                       inRect:r];
  for (NSUInteger i = 0; i < [rows count]; i++) {
    NSRect b = [rowBrackets[i] rectValue];
    NSBezierPath *path = [NSBezierPath bezierPath];
    [path moveToPoint:NSMakePoint(NSMaxX(b), NSMinY(b))];
    [path lineToPoint:NSMakePoint(NSMinX(b), NSMinY(b))];
    [path lineToPoint:NSMakePoint(NSMinX(b), NSMaxY(b))];
    [path lineToPoint:NSMakePoint(NSMaxX(b), NSMaxY(b))];
    [path setLineWidth:line];
    [path stroke];
    NSString *label = rows[i];
    NSSize size = [label sizeWithAttributes:attrs];
    NSAffineTransform *turn = [NSAffineTransform transform];
    [NSGraphicsContext saveGraphicsState];
    [turn translateXBy:NSMinX(b) - gap yBy:NSMidY(b) + size.width / 2];
    [turn rotateByDegrees:-90];
    [turn concat];
    [label drawAtPoint:NSZeroPoint withAttributes:attrs];
    [NSGraphicsContext restoreGraphicsState];
  }

  NSArray<NSValue *> *colBrackets = [RDLPageGeometry columnGroupBracketsForCount:[cols count]
                                                                          inRect:r];
  for (NSUInteger i = 0; i < [cols count]; i++) {
    NSRect b = [colBrackets[i] rectValue];
    NSBezierPath *path = [NSBezierPath bezierPath];
    [path moveToPoint:NSMakePoint(NSMinX(b), NSMaxY(b))];
    [path lineToPoint:NSMakePoint(NSMinX(b), NSMinY(b))];
    [path lineToPoint:NSMakePoint(NSMaxX(b), NSMinY(b))];
    [path lineToPoint:NSMakePoint(NSMaxX(b), NSMaxY(b))];
    [path setLineWidth:line];
    [path stroke];
    NSString *label = cols[i];
    NSSize size = [label sizeWithAttributes:attrs];
    [label drawAtPoint:NSMakePoint(NSMidX(b) - size.width / 2,
                                   NSMinY(b) - size.height - gap / 2)
        withAttributes:attrs];
  }
}

// The subreport's contents are not rendered; double-clicking opens it in its own window.
- (void)drawSubreport:(RDLSubreport *)sub inRect:(NSRect)r {
  NSString *name = [sub.reportName length] ? sub.reportName : @"(no report)";
  [self drawPlaceholder:[NSString stringWithFormat:@"Subreport: %@", name] inRect:r];
}

- (void)drawPlaceholder:(NSString *)label inRect:(NSRect)r {
  [[NSColor colorWithCalibratedWhite:0.94 alpha:1.0] set];
  NSRectFill(r);
  NSBezierPath *frame = [NSBezierPath bezierPathWithRect:NSInsetRect(r, 0.5, 0.5)];
  CGFloat pattern[2] = {4, 3};
  [frame setLineDash:pattern count:2 phase:0];
  [[NSColor colorWithCalibratedWhite:0.55 alpha:1.0] set];
  [frame stroke];

  NSMutableParagraphStyle *centred = [[NSMutableParagraphStyle alloc] init];
  [centred setAlignment:NSTextAlignmentCenter];
  [centred setLineBreakMode:NSLineBreakByTruncatingMiddle];
  NSDictionary *attrs = @{
    NSFontAttributeName : [NSFont systemFontOfSize:10],
    NSForegroundColorAttributeName : [NSColor colorWithCalibratedWhite:0.35 alpha:1.0],
    NSParagraphStyleAttributeName : centred
  };
  NSSize size = [label sizeWithAttributes:attrs];
  [label drawInRect:NSMakeRect(NSMinX(r) + 4, NSMidY(r) - size.height / 2,
                               MAX(NSWidth(r) - 8, 1), size.height)
     withAttributes:attrs];
}

- (void)drawItem:(RDLItem *)it origin:(NSPoint)origin {
  [self drawItem:it inRect:[_geometry rectForItem:it origin:origin]];
}

// MS-RDL ignores an item's own box inside CellContents, so cell contents take the cell's rect.
+ (NSRect)textRectForStyle:(RDLStyle *)style inRect:(NSRect)rect {
  CGFloat padL = RDLCanvasPadding(style.paddingLeft);
  CGFloat padT = RDLCanvasPadding(style.paddingTop);
  CGFloat padR = RDLCanvasPadding(style.paddingRight);
  CGFloat padB = RDLCanvasPadding(style.paddingBottom);
  return NSMakeRect(NSMinX(rect) + kRDLTextInsetX + padL, NSMinY(rect) + kRDLTextInsetY + padT,
                    NSWidth(rect) - 2 * kRDLTextInsetX - padL - padR,
                    NSHeight(rect) - 2 * kRDLTextInsetY - padT - padB);
}

- (void)drawItem:(RDLItem *)it inRect:(NSRect)r {
  BOOL sel = [_ctx.selection isSelectedItem:it];
  if ([it isKindOfClass:[RDLLine class]]) {
    // The rect is clamped to a point tall so a flat line shows; direction comes from width/height.
    [RDLLinePainter drawLineOfStyle:it.style inRect:r width:it.width height:it.height scale:1.0];
  } else if ([it isKindOfClass:[RDLRectangle class]]) {
    [RDLBorderPainter fillBackgroundOfStyle:it.style inRect:r];
    [RDLBorderPainter drawBorderOfStyle:it.style inRect:r scale:1.0];
    for (RDLItem *child in RDLItemsInPaintOrder(it.childItems))
      [self drawItem:child origin:NSMakePoint(NSMinX(r), NSMinY(r))];
  } else if ([it isKindOfClass:[RDLTablix class]]) {
    // Handles appear only once the tablix is being worked in, as in Report Builder.
    BOOL active = [self tablixIsActive:(RDLTablix *)it];
    if (active)
      [self drawTablixHandleBand:(RDLTablix *)it inRect:r active:YES selected:sel];
    [self drawTablix:(RDLTablix *)it inRect:r];
    if (active)
      RDLDrawGroupBrackets((RDLTablix *)it, r);
  } else if ([it isKindOfClass:[RDLSubreport class]]) {
    [self drawSubreport:(RDLSubreport *)it inRect:r];
  } else if ([it isKindOfClass:[RDLBarcode class]]) {
    // Only text the code will say is drawn as one: an expression's source would scan as the wrong text.
    RDLBarcode *code = (RDLBarcode *)it;
    [RDLBorderPainter fillBackgroundOfStyle:it.style inRect:r];
    NSString *kind = RDLStringFromBarcodeSymbology(code.symbology);
    RDLBarcodePattern *pattern = code.value.isExpression
                                     ? nil
                                     : [RDLBarcodePattern patternOfText:code.value.literal symbology:code.symbology];
    if (pattern)
      [RDLBarcodePainter fillRects:[pattern rectsInBox:r dotsPerUnit:0]
                             scale:1.0
                                at:NSZeroPoint
                             color:it.style.color];
    else if (code.value.isExpression)
      [self drawPlaceholder:[NSString stringWithFormat:@"%@: %@", kind, code.value.placeholder] inRect:r];
    else
      [self drawPlaceholder:kind inRect:r];
    [RDLBorderPainter drawBorderOfStyle:it.style inRect:r scale:1.0];
  } else if ([it isKindOfClass:[RDLUnsupportedItem class]]) {
    RDLUnsupportedItem *u = (RDLUnsupportedItem *)it;
    NSString *what = [u.customType length]
                         ? [NSString stringWithFormat:@"%@ (%@)", u.rdlElementName, u.customType]
                         : u.rdlElementName;
    [self drawPlaceholder:[NSString stringWithFormat:@"%@: not supported", what] inRect:r];
  } else if ([it isKindOfClass:[RDLChart class]]) {
    // Drawn by the same RDLChartRenderer plan as the PDF and HTML backends.
    RDLLaidOutChart *preview = [RDLLayoutEngine laidOutChart:(RDLChart *)it
                                                    inReport:_ctx.report
                                                 paramValues:[_ctx.document suppliedParameters]];
    [RDLChartRenderer drawChart:preview inRect:r];
  } else {
    [RDLBorderPainter fillBackgroundOfStyle:it.style inRect:r];
    [RDLBorderPainter drawBorderOfStyle:it.style inRect:r scale:1.0];
    NSRect textRect = [RDLCanvasRenderer textRectForStyle:it.style inRect:r];
    BOOL editorCoversThisText =
        _overlay.editingItem == it;
    if (!editorCoversThisText) {
      RDLTextbox *tb = [it isKindOfClass:[RDLTextbox class]] ? (RDLTextbox *)it : nil;
      NSAttributedString *text =
          [tb.paragraphs count]
              ? [RDLTextAttributes attributedStringForParagraphs:[tb paragraphsAsDesigned]
                                                       baseStyle:it.style
                                                           scale:1.0]
              : RDLAttributedText(tb ? [tb textAsDesigned] : it.rdlElementName, it.style);
      [RDLTextAttributes drawText:text inTextRect:textRect clippedTo:r];
    }
  }
  if (sel) {
    [[NSColor colorWithCalibratedRed:0.1 green:0.1 blue:0.09 alpha:1] set];
    NSFrameRect(NSInsetRect(r, -1, -1));
    if (it != [_ctx selectedItem])
      return;
    for (NSString *kind in RDLHandleKinds())
      NSRectFill(NSInsetRect(RDLHandleRectOfKind(kind, r), 1, 1));
  }
}

@end
