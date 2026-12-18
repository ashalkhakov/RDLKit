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

// The marks inside a tablix handle, at 100%: how far a bracket or a grip is
// inset from the handle's edge, how far a bracket's ends turn in, and the gap
// between one grip stroke and the next. Named rather than written into the
// drawing, because each is multiplied by the zoom in two places.
static const CGFloat kRDLHandleInset = 3.0;
static const CGFloat kRDLHandleTick = 4.0;
static const CGFloat kRDLHandleGripStep = 3.0;
// A group bracket's label, at 100%, and how far it sits off the bracket.
static const CGFloat kRDLBracketLabelSize = 8.0;
static const CGFloat kRDLBracketLabelGap = 2.0;

// A text box's text is drawn just inside its box, so a border does not sit on
// top of the first glyph. This is the canvas's own breathing room, on top of
// whatever Padding the style asks for.
static const CGFloat kRDLTextInsetX = 2.0;
static const CGFloat kRDLTextInsetY = 1.0;

// One side of a style's Padding, in model points. The same conversion was
// written out once per side, and the bottom one was missing.
static CGFloat RDLCanvasPadding(RDLLength *length) {
  return [length inches] * RDLPointsPerInch;
}

// The canvas is the one place that draws text at a scale other than 1: its
// Everything about the translation is shared (RDLTextAttributes). Text is laid
// out at its real size in model space; the view transform makes it bigger.
static NSAttributedString *RDLAttributedText(NSString *text, RDLStyle *style) {
  return [RDLTextAttributes attributedStringForText:text style:style scale:1.0];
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

// A tablix on the canvas is its design-time grid: every row of the TablixBody
// by every column of it, with whatever each cell holds drawn inside it. It used
// to be two rows painted from `columnSpecs` -- a header and a value, as text --
// which could not show a cell holding anything but a text box, and could not
// show the subtotal rows at all.
// Whether this tablix is what the person is working in: it is selected, or one
// of its cells is, or something inside one of them. That is when its handle
// band and its group brackets are worth the ink.
- (BOOL)tablixIsActive:(RDLTablix *)tablix {
  return tablix != nil && tablix == [_ctx engagedTablix];
}

// The strip above and to the left of the grid: what you point at to select the
// whole region, since every click inside it lands in a cell. Report Builder's
// row and column handles are the same idea and the same place.
// The handles: one per column across the top, one per row down the left, and
// the corner where they meet -- Report Builder's, in the same place and for the
// same reasons. A single grey bar with tick marks was not enough to read as
// something you take hold of, so each handle is drawn as its own raised cell.
- (void)drawTablixHandleBand:(RDLTablix *)tablix
                      inRect:(NSRect)r
                      active:(BOOL)active
                    selected:(BOOL)selected {
  NSRect band = RDLTablixHandleRect(r);
  CGFloat thickness = RDLTablixHandleBand;
  // The marks inside a handle are written at 100% in model space; the view
  // transform scales them with everything else, so a band that is twice as
  // thick gets brackets and grips twice as big rather than the same hairlines
  // lost in more grey.
  CGFloat inset = kRDLHandleInset;
  CGFloat tick = kRDLHandleTick;
  CGFloat line = 1.0;
  NSColor *fill = selected ? [NSColor colorWithCalibratedRed:0.55 green:0.66 blue:0.85 alpha:1.0]
                           : (active ? [NSColor colorWithCalibratedWhite:0.74 alpha:1.0]
                                     : [NSColor colorWithCalibratedWhite:0.84 alpha:1.0]);
  NSColor *edge = selected ? [NSColor colorWithCalibratedRed:0.24 green:0.36 blue:0.60 alpha:1.0]
                           : [NSColor colorWithCalibratedWhite:0.45 alpha:1.0];
  NSColor *highlight = [NSColor colorWithCalibratedWhite:1.0 alpha:0.55];

  // One handle: filled, with a light top edge and a dark outline, so a row of
  // them reads as a row of separate things rather than as one bar.
  void (^handle)(NSRect) = ^(NSRect box) {
    [fill set];
    NSRectFill(box);
    [highlight set];
    NSRectFill(NSMakeRect(NSMinX(box), NSMinY(box), NSWidth(box), line));
    [edge set];
    NSFrameRectWithWidth(box, line);
  };

  // The corner: takes hold of the whole region, and nothing else.
  handle(NSMakeRect(NSMinX(band), NSMinY(band), thickness, thickness));

  // A bracket, for a row or column that belongs to a group: its place is the
  // nesting of the groups, which is changed in the tablix editor's group
  // lists. Report Builder draws the same distinction, and for the same reason
  // -- so that what cannot be dragged does not look draggable.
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
  // A grip, for a column that can be picked up: three short strokes, which is
  // what says "drag me" without a word.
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

  // Where a column being dragged would land.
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

  // The header row keeps the background rdlBuildTable gives it, so the grid
  // reads as a table rather than as a stack of boxes.
  if (rows > 0) {
    NSRect header = [RDLTablixGeometry cellRectOf:it itemRect:r row:0 column:0];
    [RDLColorFromHex(@"#ece6d8") set];
    NSRectFill(NSMakeRect(NSMinX(r), NSMinY(r), NSWidth(r), MIN(NSHeight(header), NSHeight(r))));
  }

  // Hovered cell highlight: shows which cell a click would select.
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
      // A cell merged with its neighbours is drawn once, across all of them;
      // the places it covers draw nothing, or the same item would be painted
      // again in the space it already fills.
      if ([RDLTablixGeometry tablix:it isCoveredAtRow:row column:col])
        continue;
      NSRect cell = [RDLTablixGeometry mergedCellRectOf:it itemRect:r row:row column:col];
      RDLItem *content = [RDLTablixGeometry itemOf:it inRow:row column:col];
      // An editor open over this cell leaves it blank, the way an item being
      // edited elsewhere on the canvas is left blank.
      BOOL editing = _overlay.editingItem == content && content != nil;
      if (content != nil && !editing)
        [self drawItem:content inRect:cell];
    }
  }

  // A selected empty cell: there is no item to frame, so the cell is framed.
  // Without it, emptying a cell would look like losing it.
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

  // The grid last, over the contents, so the lines are not painted on by a
  // cell's own background.
  [[NSColor colorWithCalibratedWhite:0.72 alpha:1] set];
  CGFloat gridBottom = NSMinY(r);
  for (NSUInteger row = 0; row < rows; row++)
    gridBottom = NSMaxY([RDLTablixGeometry cellRectOf:it itemRect:r row:row column:0]);
  // Segment by segment, so a line does not run through a merged cell: two
  // places that are one cell have nothing drawn between them.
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
  // The backdrop is the view's own, so it is filled before the transform: it
  // covers whatever part of the canvas is on screen, at any zoom.
  [[NSColor colorWithCalibratedWhite:0.11 alpha:1] set];
  NSRectFill(bounds);
  // From here down everything is in model space -- points at 100% -- and the
  // zoom is applied once, here, the way a scene is drawn and then viewed.
  [[NSGraphicsContext currentContext] saveGraphicsState];
  [RDLCanvasViewTransform(_ctx.zoom) concat];
  NSRect paper = geo.paperRect;
  [RDLColorFromHex(@"#f6f1e8") set];
  NSRectFill(paper);
  NSFrameRect(paper);

  // Shade the margins so the printable area reads as the page.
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

    // The band name runs up the left edge, rotated -- for a band with room
    // for it. A page header or footer with no height is no band yet (a
    // blank report has neither), and its name was drawn over the body's,
    // where both start: "Bagy Header".
    if (NSHeight(br) >= 1) {
      [[NSGraphicsContext currentContext] saveGraphicsState];
      NSAffineTransform *xf = [NSAffineTransform transform];
      [xf translateXBy:NSMinX(br) - 12 yBy:NSMinY(br) + 8];
      [xf rotateByDegrees:90];
      [xf concat];
      [[RDLItemFactory titleForBandKey:bf.bandKey] drawAtPoint:NSZeroPoint
                                                withAttributes:labelAttr];
      [[NSGraphicsContext currentContext] restoreGraphicsState];
    }

    for (RDLItem *it in RDLItemsInPaintOrder(bf.band.items))
      [self drawItem:it origin:NSMakePoint(NSMinX(br), NSMinY(br))];
  }
  // What the drag is lining itself up with, over the items it runs across.
  for (NSValue *guide in overlay.guides) {
    [[NSColor colorWithCalibratedRed:0.85 green:0.30 blue:0.45 alpha:0.9] set];
    NSRect line = [guide rectValue];
    NSRectFill(NSMakeRect(NSMinX(line), NSMinY(line), MAX(NSWidth(line), 1), MAX(NSHeight(line), 1)));
  }
  // The box being drawn to take hold of several items, over everything it is
  // being drawn across.
  if (!NSIsEmptyRect(overlay.marqueeRect)) {
    [[NSColor colorWithCalibratedRed:0.24 green:0.36 blue:0.60 alpha:0.15] set];
    NSRectFillUsingOperation(overlay.marqueeRect, NSCompositeSourceOver);
    [[NSColor colorWithCalibratedRed:0.24 green:0.36 blue:0.60 alpha:0.9] set];
    NSFrameRect(overlay.marqueeRect);
  }
  [[NSGraphicsContext currentContext] restoreGraphicsState];
}

// The group structure at a glance, the way Report Builder shows it: a bracket
// outside the region per group, nested outwards, labelled with the field. Rows
// bracket down the left, columns across the top, so a crosstab reads as the two
// axes it is. Drawn only for the selected tablix -- it is orientation, not
// decoration, and on every region at once it would be noise. Where each bracket
// goes is RDLPageGeometry's, so it can be checked without drawing.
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
    // Along the bracket, turned to read with it.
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

// A subreport is a reference to another file, and the canvas says so rather
// than pretending to render it: which report, and -- once the definition has
// been loaded -- how tall it will actually be is a question about data this
// canvas has not got. Double-clicking it opens that report in a window of its
// own, which is where its contents are edited.
- (void)drawSubreport:(RDLSubreport *)sub inRect:(NSRect)r {
  NSString *name = [sub.reportName length] ? sub.reportName : @"(no report)";
  [self drawPlaceholder:[NSString stringWithFormat:@"Subreport: %@", name] inRect:r];
}

// A dashed box with one centred line in it: what the canvas draws for an item
// whose contents it does not render itself.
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

// The same item, drawn where something else decides it goes: a tablix cell,
// whose contents take the cell's rect because MS-RDL ignores an item's own box
// inside CellContents.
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
    // The item's own width and height, not the rect: the rect is clamped to a
    // point tall so a flat line can still be seen, which is the very thing the
    // direction is read from.
    [RDLLinePainter drawLineOfStyle:it.style inRect:r width:it.width height:it.height scale:1.0];
  } else if ([it isKindOfClass:[RDLRectangle class]]) {
    [RDLBorderPainter fillBackgroundOfStyle:it.style inRect:r];
    [RDLBorderPainter drawBorderOfStyle:it.style inRect:r scale:1.0];
    for (RDLItem *child in RDLItemsInPaintOrder(it.childItems))
      [self drawItem:child origin:NSMakePoint(NSMinX(r), NSMinY(r))];
  } else if ([it isKindOfClass:[RDLTablix class]]) {
    // A tablix nobody is working in is just its cells: no band, no brackets,
    // nothing hanging outside its own rect over whatever is next to it. One
    // click makes it the region being worked in, and then the handle band
    // comes out -- Report Builder's two steps, and the reason its handles do
    // not cover the report while you are looking at it.
    BOOL active = [self tablixIsActive:(RDLTablix *)it];
    // The band first, under the grid's own lines, then the region, then the
    // group brackets over both -- the brackets say what the region is grouped
    // by, and they belong on top of the band they run along.
    if (active)
      [self drawTablixHandleBand:(RDLTablix *)it inRect:r active:YES selected:sel];
    [self drawTablix:(RDLTablix *)it inRect:r];
    if (active)
      RDLDrawGroupBrackets((RDLTablix *)it, r);
  } else if ([it isKindOfClass:[RDLSubreport class]]) {
    [self drawSubreport:(RDLSubreport *)it inRect:r];
  } else if ([it isKindOfClass:[RDLUnsupportedItem class]]) {
    // Kept in the file and on the page, but not something this canvas can
    // draw: the box says what it is, so it can still be moved and sized.
    RDLUnsupportedItem *u = (RDLUnsupportedItem *)it;
    NSString *what = [u.customType length]
                         ? [NSString stringWithFormat:@"%@ (%@)", u.rdlElementName, u.customType]
                         : u.rdlElementName;
    [self drawPlaceholder:[NSString stringWithFormat:@"%@: not supported", what] inRect:r];
  } else if ([it isKindOfClass:[RDLChart class]]) {
    // The canvas shows the real chart, not a stand-in: the model is laid out
    // against whatever data is bound and drawn by the same RDLChartRenderer
    // plan the PDF and HTML backends use, so what is on the canvas is what
    // gets exported.
    RDLLaidOutChart *preview = [RDLLayoutEngine laidOutChart:(RDLChart *)it
                                                    inReport:_ctx.report
                                                 paramValues:[_ctx.document suppliedParameters]];
    [RDLChartRenderer drawChart:preview inRect:r];
  } else {
    // Textbox (and unknown kinds): full WYSIWYG preview — background, border,
    // padding and the attributed value.
    [RDLBorderPainter fillBackgroundOfStyle:it.style inRect:r];
    [RDLBorderPainter drawBorderOfStyle:it.style inRect:r scale:1.0];
    NSRect textRect = [RDLCanvasRenderer textRectForStyle:it.style inRect:r];
    BOOL editorCoversThisText =
        _overlay.editingItem == it;
    if (!editorCoversThisText) {
      RDLTextbox *tb = [it isKindOfClass:[RDLTextbox class]] ? (RDLTextbox *)it : nil;
      NSAttributedString *text =
          [tb.paragraphs count]
              ? [RDLTextAttributes attributedStringForParagraphs:[tb paragraphsAsWritten]
                                                       baseStyle:it.style
                                                           scale:1.0]
              : RDLAttributedText(tb ? [tb textAsWritten] : it.rdlElementName, it.style);
      // Placed and cut as the preview and the export place and cut it.
      [RDLTextAttributes drawText:text inTextRect:textRect clippedTo:r];
    }
  }
  if (sel) {
    [[NSColor colorWithCalibratedRed:0.1 green:0.1 blue:0.09 alpha:1] set];
    NSFrameRect(NSInsetRect(r, -1, -1));
    // The grips belong to the item a drag would resize, which is the one the
    // inspector is showing: with several selected, the first of them.
    if (it != [_ctx selectedItem])
      return;
    // The eight grips, where the hit test looks for them.
    for (NSString *kind in RDLHandleKinds())
      NSRectFill(NSInsetRect(RDLHandleRectOfKind(kind, r), 1, 1));
  }
}

@end
