/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLDesignerTestSupport.h"
#import "RDLSnapGuides.h"
#import "RDLCanvasInteraction.h"
#import "RDLCanvasRenderer.h"
#import "RDLCanvasView.h"



@interface RDLCanvasTests : RDLDesignerTestCase
@end
@implementation RDLCanvasTests

// A XIB's action, made from a name, is not always == the compiler's @selector() on GNUstep.
- (void)testTheEditItemsAreValidatedByTheirActionsNames {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLCanvasView *canvas = [[RDLCanvasView alloc] initWithFrame:NSMakeRect(0, 0, 900, 900)
                                                       context:ctx];
  NSMenuItem *(^named)(NSString *) = ^NSMenuItem *(NSString *action) {
    return [[NSMenuItem alloc] initWithTitle:@"x" action:NSSelectorFromString(action) keyEquivalent:@""];
  };
  NSArray<NSString *> *needSelection = @[ @"copy:", @"cut:", @"duplicate:", @"delete:" ];
  [ctx.selection selectReport];
  for (NSString *action in needSelection)
    if ([canvas validateMenuItem:named(action)])
      XCTFail(@"%@ should be disabled with nothing selected", action);
  RDLItem *first = report.body.items.firstObject;
  [ctx.selection selectItems:@[ first ] inBandWithKey:@"body"];
  for (NSString *action in needSelection)
    if (![canvas validateMenuItem:named(action)])
      XCTFail(@"%@ should be enabled with %@ selected", action, first.name);
  if ([canvas validateMenuItem:named(@"paste:")] != [ctx canPaste])
    XCTFail(@"%@", @"Paste should be enabled when there is something to paste");
}

- (void)testABandsNameStaysBesideItsOwnBand {
  RDLReport *r = [RDLReport emptyReportNamed:@"Bands"];
  r.pageHeader.height = 0.25;
  r.body.height = 2.0;
  r.pageFooter.height = 0.6;
  RDLPageGeometry *g = [RDLPageGeometry geometryForReport:r paperOrigin:NSZeroPoint];
  for (RDLBandFrame *band in g.bandFrames) {
    CGFloat length = [band labelLength];
    XCTAssertTrue(length == 0 || RDLBandLabelInset + length <= NSHeight(band.frame) - RDLBandLabelInset,
                  @"%@'s name runs %.1f down a band %.1f tall", band.bandKey, length, NSHeight(band.frame));
  }
  XCTAssertEqual([g.bandFrames[0] labelLength], 0.0, @"a quarter-inch header has no room for its name");
  XCTAssertGreaterThan([g.bandFrames[1] labelLength], 0.0, @"the body's name is shown");
}

- (void)testNoSampleRulesAreSloped {
  for (NSDictionary *entry in [RDLSamples catalog]) {
    RDLReport *report = [RDLSamples reportWithId:entry[@"id"]];
    for (RDLItem *item in [report allItemsIncludingNested]) {
      if (![item isKindOfClass:[RDLLine class]])
        continue;
      // Both at once is a diagonal, which no sample means to draw.
      if (item.width > 0.001 && item.height > 0.001)
        XCTFail(@"%@'s %@ is %gin by %gin, which is a slope", entry[@"id"], item.name, item.width,
                item.height);
    }
  }
}

// A line runs corner to corner of its box, so any height is a slope; the resize floor used to stop it lying flat.
- (void)testALineIsFlatAndCanBeDraggedFlat {
  RDLReport *report = [RDLReport emptyReportNamed:@"Ruled"];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  [ctx addItemOfKind:RDLItemKindLine];
  RDLLine *line = nil;
  for (RDLItem *item in report.body.items)
    if ([item isKindOfClass:[RDLLine class]])
      line = (RDLLine *)item;
  if (line == nil) {
    XCTFail(@"%@", @"a line should be insertable");
    return;
  }
  if (line.height != 0)
    XCTFail(@"a line should be inserted flat, this one is %g high", line.height);
  if (line.width <= 0)
    XCTFail(@"%@", @"and long enough to be a rule across the page");

  [ctx.editor resizeItem:line toWidth:3 height:0.6];
  if (fabs(line.height - 0.6) > 0.001) {
    XCTFail(@"the line should have taken the slope, it is %g high", line.height);
    return;
  }
  NSRect was = NSMakeRect(line.left, line.top, line.width, line.height);
  NSRect flat = RDLRectResizedByHandle(was, RDLHandleSouth, NSMakeSize(0, -0.6), 0);
  if (NSHeight(flat) > 0.0001)
    XCTFail(@"dragging the bottom up to the top should leave no height, it leaves %g",
            NSHeight(flat));
  // A box no one can grab is worse than a short one.
  NSRect box = RDLRectResizedByHandle(was, RDLHandleSouth, NSMakeSize(0, -0.6), 0.05);
  if (NSHeight(box) < 0.05 - 0.0001)
    XCTFail(@"a box should keep its least size, this one is %g high", NSHeight(box));
}

// The hit test is given a few points either side of a flat line; its box and handles are unchanged.
- (void)testAFlatLineCanStillBeClicked {
  RDLReport *report = [RDLReport emptyReportNamed:@"Rules"];
  RDLLine *rule = [[RDLLine alloc] init];
  rule.name = @"HRule";
  rule.left = 0.5;
  rule.top = 1;
  rule.width = 3;
  rule.height = 0;
  [report.body.items addObject:rule];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLCanvasView *canvas = [[RDLCanvasView alloc] initWithFrame:NSMakeRect(0, 0, 900, 1200) context:ctx];
  NSRect lineRect = NSZeroRect;
  if (![[canvas geometry] findRectOfItem:rule rect:&lineRect]) {
    XCTFail(@"%@", @"the rule should be on the page");
    return;
  }
  if (rule.height != 0)
    XCTFail(@"the rule itself should have no height, it has %g", rule.height);
  if (NSHeight(lineRect) > 2)
    XCTFail(@"and its box should be a point tall, it is %g", NSHeight(lineRect));
  NSString *kind = nil;
  for (NSNumber *offset in @[ @3, @(-3) ]) {
    CGFloat dy = [offset doubleValue];
    RDLItem *hit = [[canvas geometry] itemAtPoint:NSMakePoint(NSMidX(lineRect), NSMidY(lineRect) + dy)
                                             kind:&kind
                                          bandKey:NULL
                                             rect:NULL];
    if (hit != rule)
      XCTFail(@"a click %g points from the rule should select it, it found %@", dy, hit.name);
  }
  RDLItem *farAway = [[canvas geometry] itemAtPoint:NSMakePoint(NSMidX(lineRect), NSMidY(lineRect) - 30)
                                           kind:&kind
                                        bandKey:NULL
                                           rect:NULL];
  if (farAway == rule)
    XCTFail(@"%@", @"but not half an inch away from it");
}

- (void)testTheTextRectTakesPaddingOnAllFourSides {
  RDLStyle *style = [[RDLStyle alloc] init];
  style.paddingLeft = [RDLLength points:4];
  style.paddingRight = [RDLLength points:6];
  style.paddingTop = [RDLLength points:8];
  style.paddingBottom = [RDLLength points:10];

  NSRect text = [RDLCanvasRenderer textRectForStyle:style inRect:NSMakeRect(0, 0, 200, 100)];
  NSRect want = NSMakeRect(2 + 4, 1 + 8, 200 - 4 - 4 - 6, 100 - 2 - 8 - 10);
  if (!NSEqualRects(text, want))
    XCTFail(@"the text rect is %@, expected %@", NSStringFromRect(text), NSStringFromRect(want));

  NSRect bare = [RDLCanvasRenderer textRectForStyle:[[RDLStyle alloc] init]
                                             inRect:NSMakeRect(0, 0, 200, 100)];
  if (!NSEqualRects(bare, NSMakeRect(2, 1, 196, 98)))
    XCTFail(@"an unpadded text rect is %@", NSStringFromRect(bare));
}

- (void)testTheViewTransformScalesAndInvertsExactly {
  NSAffineTransform *xf = RDLCanvasViewTransform(2.0);
  NSPoint scaled = [xf transformPoint:NSMakePoint(30, 40)];
  if (!NSEqualPoints(scaled, NSMakePoint(60, 80)))
    XCTFail(@"at 200%% the point drew at %@", NSStringFromPoint(scaled));
  NSSize size = [xf transformSize:NSMakeSize(10, 5)];
  if (!NSEqualSizes(size, NSMakeSize(20, 10)))
    XCTFail(@"at 200%% the size drew as %@", NSStringFromSize(size));

  NSPoint back = RDLModelPointFromView(scaled, 2.0);
  if (!NSEqualPoints(back, NSMakePoint(30, 40)))
    XCTFail(@"the point came back as %@", NSStringFromPoint(back));
  if (!NSEqualPoints(RDLModelPointFromView(NSMakePoint(15, 25), 0.5), NSMakePoint(30, 50)))
    XCTFail(@"%@", @"zooming out should move a click further down the page, not nearer");

  // A zoom nobody set is 100%, not a division by zero.
  if (!NSEqualPoints(RDLModelPointFromView(NSMakePoint(7, 9), 0), NSMakePoint(7, 9)))
    XCTFail(@"%@", @"a zoom of nothing should leave a point where it is");
}

// Without this, taking the transform out of the drawing broke nothing anyone could see.
// The paper's left edge is a hard step from the dark backdrop, so it can be found by looking.
- (void)testTheCanvasDrawsThroughTheViewTransform {
  RDLReport *report = [RDLReport emptyReportNamed:@"Transform"];
  NSPoint origin = [RDLPageGeometry defaultPaperOrigin];

  for (NSNumber *z in @[ @1.0, @2.0 ]) {
    CGFloat zoom = [z doubleValue];
    RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
    ctx.zoom = zoom;
    NSSize size = [RDLPageGeometry canvasSizeForReport:report zoom:zoom];
    RDLCanvasView *view =
        [[RDLCanvasView alloc] initWithFrame:NSMakeRect(0, 0, size.width, size.height) context:ctx];
    [view setFrameSize:size];

    // A little way down the paper, so the scan crosses its left edge rather than the empty canvas above it.
    NSRect strip = NSMakeRect(0, origin.y * zoom + 20, MIN(400.0, size.width), 4);
    NSBitmapImageRep *rep = RDLRenderViewRegion(view, strip);

    NSInteger edge = -1;
    for (NSInteger x = 0; x < [rep pixelsWide] && edge < 0; x++)
      if ([[rep colorAtX:x y:0] brightnessComponent] > 0.5)
        edge = x;
    if (edge < 0) {
      XCTFail(@"at %.0f%% the paper was not found on the canvas at all", zoom * 100);
      continue;
    }
    if (fabs((CGFloat)edge - origin.x * zoom) > 2.0)
      XCTFail(@"at %.0f%% the paper starts at %ld, expected %.0f", zoom * 100, (long)edge,
              origin.x * zoom);
  }
}

// A line's rect alone cannot say which way it runs, so the canvas must pass its width and height.
// Counts a colour nothing else draws in: counting dark pixels passed even with the painter taken out.
- (void)testTheCanvasDrawsALineTheWayItsBoxSaysItRuns {
  for (NSNumber *vertical in @[ @YES, @NO ]) {
    BOOL down = [vertical boolValue];
    RDLReport *report = [RDLReport emptyReportNamed:@"Lines"];
    RDLLine *line = [[RDLLine alloc] init];
    line.name = down ? @"Down" : @"Across";
    line.left = 0.5;
    line.top = 0.5;
    line.width = down ? 0 : 1.5;
    line.height = down ? 1.5 : 0;
    line.style.border = [RDLBorder solidColor:@"#ff0000"];
    line.style.border.width = [RDLLength points:2];
    [report.body.items addObject:line];

    RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
    NSSize size = [RDLPageGeometry canvasSizeForReport:report zoom:1.0];
    RDLCanvasView *view =
        [[RDLCanvasView alloc] initWithFrame:NSMakeRect(0, 0, size.width, size.height) context:ctx];
    [view setFrameSize:size];

    RDLPageGeometry *g = [RDLPageGeometry geometryForReport:report
                                                paperOrigin:[RDLPageGeometry defaultPaperOrigin]];
    NSRect lineRect = NSZeroRect;
    if (![g findRectOfItem:line rect:&lineRect]) {
      XCTFail(@"%@", @"the line should have a rect on the canvas");
      return;
    }

    // A line running down inks nearly every row of the strip; one running across only the first few.
    NSRect strip = NSMakeRect(NSMinX(lineRect) - 6, NSMinY(lineRect), 12, 60);
    NSBitmapImageRep *rep = RDLRenderViewRegion(view, strip);

    NSInteger inked = 0;
    for (NSInteger row = 0; row < [rep pixelsHigh]; row++)
      for (NSInteger col = 0; col < [rep pixelsWide]; col++) {
        NSColor *c =
            [[rep colorAtX:col y:row] colorUsingColorSpace:[NSColorSpace deviceRGBColorSpace]];
        if ([c redComponent] > 0.5 && [c greenComponent] < 0.3 && [c blueComponent] < 0.3) {
          inked++;
          break;
        }
      }
    NSInteger rows = [rep pixelsHigh];
    if (down && inked < rows / 2)
      XCTFail(@"a line with no width inked %ld of %ld rows; it is being drawn across",
              (long)inked, (long)rows);
    if (!down && inked > 5)
      XCTFail(@"a line with no height inked %ld of %ld rows; it is being drawn down",
              (long)inked, (long)rows);
  }
}

- (void)testPageGeometry {
  RDLReport *r = [RDLReport emptyReportNamed:@"Geometry"];
  // Letter, 1in margins all round, so the arithmetic is easy to read.
  r.page.pageWidth = 8.5;
  r.page.pageHeight = 11.0;
  r.page.leftMargin = r.page.rightMargin = r.page.topMargin = r.page.bottomMargin = 1.0;
  r.pageHeader.height = 1.0;
  r.body.height = 4.0;
  r.pageFooter.height = 0.5;

  RDLTextbox *header = [[RDLTextbox alloc] init];
  header.name = @"HeaderText";
  header.left = 0.5;
  header.top = 0.25;
  header.width = 2.0;
  header.height = 0.3;
  [r.pageHeader.items addObject:header];

  RDLRectangle *box = [[RDLRectangle alloc] init];
  box.name = @"Box";
  box.left = 1.0;
  box.top = 1.0;
  box.width = 3.0;
  box.height = 2.0;
  RDLTextbox *inner = [[RDLTextbox alloc] init];
  inner.name = @"Inner";
  inner.left = 0.5;
  inner.top = 0.5;
  inner.width = 1.0;
  inner.height = 0.4;
  [box.items addObject:inner];
  [r.body.items addObject:box];

  RDLPageGeometry *g = [RDLPageGeometry geometryForReport:r
paperOrigin:NSMakePoint(0, 0)];

  if (fabs(NSWidth(g.paperRect) - 8.5 * 72) > 0.01)
    XCTFail(@"%@", @"paper width should be the page width in points");

  if ([g.bandFrames count] != 3)
    XCTFail(@"%@", [NSString stringWithFormat:@"expected 3 band frames, got %lu",
                                               (unsigned long)[g.bandFrames count]]);
  else {
    RDLBandFrame *bh = g.bandFrames[0], *bb = g.bandFrames[1], *bf = g.bandFrames[2];
    if (![bh.bandKey isEqualToString:@"pageHeader"] || ![bb.bandKey isEqualToString:@"body"] ||
        ![bf.bandKey isEqualToString:@"pageFooter"])
      XCTFail(@"%@", @"band frames should follow bandKeys order");
    if (fabs(NSMinY(bh.frame) - 72.0) > 0.01)
      XCTFail(@"%@", @"the first band starts below the top margin");
    if (fabs(NSMinY(bb.frame) - (72.0 + 72.0)) > 0.01)
      XCTFail(@"%@", @"the body starts where the header ends");
    if (fabs(NSMinY(bf.frame) - (72.0 + 72.0 + 4 * 72.0)) > 0.01)
      XCTFail(@"%@", @"the footer starts where the body ends");
    if (fabs(NSWidth(bb.frame) - 6.5 * 72.0) > 0.01)
      XCTFail(@"%@", @"band width should exclude both side margins");
    if (bb.band != r.body)
      XCTFail(@"%@", @"a band frame should carry its band");
  }

  NSRect hr;
  if (![g findRectOfItem:header rect:&hr])
    XCTFail(@"%@", @"should find an item in the page header");
  else {
    if (fabs(NSMinX(hr) - (72.0 + 0.5 * 72.0)) > 0.01)
      XCTFail(@"%@", @"item x = left margin + item left");
    if (fabs(NSMinY(hr) - (72.0 + 0.25 * 72.0)) > 0.01)
      XCTFail(@"%@", @"item y = band top + item top");
  }

  NSRect ir;
  if (![g findRectOfItem:inner rect:&ir])
    XCTFail(@"%@", @"should find an item nested in a Rectangle");
  else {
    CGFloat boxX = 72.0 + 1.0 * 72.0;
    CGFloat boxY = 72.0 + 72.0 + 1.0 * 72.0;
    if (fabs(NSMinX(ir) - (boxX + 0.5 * 72.0)) > 0.01)
      XCTFail(@"%@", @"a nested item's x should be relative to its Rectangle");
    if (fabs(NSMinY(ir) - (boxY + 0.5 * 72.0)) > 0.01)
      XCTFail(@"%@", @"a nested item's y should be relative to its Rectangle");
  }

  RDLItem *orphan = [[RDLItem alloc] init];
  if ([g findRectOfItem:orphan rect:NULL])
    XCTFail(@"%@", @"an item not in the report should not be found");

  // The geometry is model space; the zoom is the view transform's.
  NSAffineTransform *at200 = RDLCanvasViewTransform(2.0);
  NSPoint drawnAt = [at200 transformPoint:NSMakePoint(NSMinX(hr), NSMinY(hr))];
  NSSize drawnSize = [at200 transformSize:NSMakeSize(NSWidth(hr), NSHeight(hr))];
  if (fabs(drawnAt.x - 2 * NSMinX(hr)) > 0.01 || fabs(drawnSize.width - 2 * NSWidth(hr)) > 0.01)
    XCTFail(@"%@", @"at 200% the same rect should be drawn twice as far out and twice as wide");

  NSString *kind = nil, *bandKey = nil;
  RDLItem *hit = [g itemAtPoint:NSMakePoint(NSMidX(hr), NSMidY(hr))
                           kind:&kind
                        bandKey:&bandKey
                           rect:NULL];
  if (hit != header)
    XCTFail(@"%@", @"clicking an item should hit it");
  if (![kind isEqualToString:RDLHandleMove])
    XCTFail(@"%@", @"the middle of an item is a move");
  if (![bandKey isEqualToString:@"pageHeader"])
    XCTFail(@"%@", @"hit testing should report the band");

  // A grip straddles the edge and would take clicks from whatever lies beside it.
  hit = [g itemAtPoint:NSMakePoint(NSMaxX(hr) - 1, NSMaxY(hr) - 1) kind:&kind bandKey:NULL rect:NULL];
  if (hit != header || ![kind isEqualToString:RDLHandleMove])
    XCTFail(@"an item with no grips shown offers none, offers %@", kind);
  g.itemWithHandles = header;
  hit = [g itemAtPoint:NSMakePoint(NSMaxX(hr), NSMaxY(hr)) kind:&kind bandKey:NULL rect:NULL];
  if (hit != header || ![kind isEqualToString:RDLHandleSouthEast])
    XCTFail(@"%@", @"the bottom-right corner is the south-east handle");
  hit = [g itemAtPoint:NSMakePoint(NSMaxX(hr), NSMidY(hr)) kind:&kind bandKey:NULL rect:NULL];
  if (hit != header || ![kind isEqualToString:RDLHandleEast])
    XCTFail(@"%@", @"the right edge is the east handle");
  hit = [g itemAtPoint:NSMakePoint(NSMidX(hr), NSMaxY(hr)) kind:&kind bandKey:NULL rect:NULL];
  if (hit != header || ![kind isEqualToString:RDLHandleSouth])
    XCTFail(@"%@", @"the bottom edge is the south handle");

  hit = [g itemAtPoint:NSMakePoint(NSMidX(ir), NSMidY(ir)) kind:NULL bandKey:NULL rect:NULL];
  if (hit != inner)
    XCTFail(@"%@", @"a nested child should be hit before its container");
  NSRect br;
  [g findRectOfItem:box rect:&br];
  hit = [g itemAtPoint:NSMakePoint(NSMaxX(br) - 4, NSMinY(br) + 2) kind:NULL bandKey:NULL rect:NULL];
  if (hit != box)
    XCTFail(@"%@", @"the Rectangle should be hit where no child is");

  if ([g itemAtPoint:NSMakePoint(2, 2) kind:NULL bandKey:NULL rect:NULL] != nil)
    XCTFail(@"%@", @"a point outside the bands should hit nothing");

  if (![[g bandKeyAtPoint:NSMakePoint(100, 80)] isEqualToString:@"pageHeader"])
    XCTFail(@"%@", @"a point in the header band should report pageHeader");
  if ([g bandKeyAtPoint:NSMakePoint(2, 2)] != nil)
    XCTFail(@"%@", @"a point in the margin should report no band");

  // The old per-band scan missed a tablix nested in a Rectangle.
  RDLTablix *nestedTablix = [[RDLTablix alloc] init];
  nestedTablix.name = @"NestedTable";
  nestedTablix.columnSpecs = @[ RDLTestColumn(1.0, @"H", @"", nil, RDLTextAlignUnspecified, RDLTablixColumnKindText, nil) ];
  [box.items addObject:nestedTablix];
  RDLTablix *topTablix = [[RDLTablix alloc] init];
  topTablix.name = @"TopTable";
  topTablix.columnSpecs = @[ RDLTestColumn(1.0, @"H", @"", nil, RDLTextAlignUnspecified, RDLTablixColumnKindText, nil) ];
  [r.body.items addObject:topTablix];

  g = [RDLPageGeometry geometryForReport:r
paperOrigin:NSMakePoint(0, 0)];
  NSArray *rects = nil;
  NSArray *tablixes = [g tablixItemsWithRects:&rects];
  if ([tablixes count] != 2)
    XCTFail(@"%@", [NSString stringWithFormat:@"expected 2 tablixes, got %lu",
                                               (unsigned long)[tablixes count]]);
  if (![tablixes containsObject:nestedTablix])
    XCTFail(@"%@", @"tablix enumeration must reach one nested in a Rectangle");
  if ([rects count] != [tablixes count])
    XCTFail(@"%@", @"every enumerated tablix should come with its rect");
}

- (void)testTablixGeometry {
  RDLTablix *t = [[RDLTablix alloc] init];
  t.name = @"T";
  t.headerHeight = 0.5;
  t.rowHeight = 0.25;
  t.columnSpecs = @[
    RDLTestColumn(2.0, @"A", @"=Fields!A.Value", nil, RDLTextAlignUnspecified, RDLTablixColumnKindText, nil),
    RDLTestColumn(1.0, @"B", @"=Fields!B.Value", nil, RDLTextAlignUnspecified, RDLTablixColumnKindText, nil),
  ];
  [t rebuildTablix];
  NSRect r = NSMakeRect(100, 200, 3.0 * 72, 60);

  if ([RDLTablixGeometry rowCountOf:t] != [t.tablixBody.rows count] || [RDLTablixGeometry columnCountOf:t] != 2)
    XCTFail(@"%@", @"a plain table's grid is its body's rows and columns");
  NSRect c0 = [RDLTablixGeometry cellRectOf:t itemRect:r row:0 column:0];
  if (fabs(NSMinX(c0) - 100) > 0.01 || fabs(NSWidth(c0) - 144) > 0.01)
    XCTFail(@"%@", @"the first cell spans the first column");
  if (fabs(NSMinY(c0) - 200) > 0.01 || fabs(NSHeight(c0) - 36) > 0.01)
    XCTFail(@"%@", @"the heading row sits at the top of the item, as tall as it is");
  NSRect c1 = [RDLTablixGeometry cellRectOf:t itemRect:r row:1 column:1];
  if (fabs(NSMinX(c1) - (100 + 144)) > 0.01 || fabs(NSMinY(c1) - (200 + 36)) > 0.01 ||
      fabs(NSHeight(c1) - 18) > 0.01)
    XCTFail(@"%@", @"the second row's second cell comes after the first column, below the heading");
  CGFloat was = t.tablixBody.rows[1].height;
  t.tablixBody.rows[1].height = 0.001;
  if ([RDLTablixGeometry heightOfRow:1 of:t] < 8.0)
    XCTFail(@"%@", @"a very short row should still get a clickable minimum");
  t.tablixBody.rows[1].height = was;

  NSUInteger row = 99, column = 99;
  if (![RDLTablixGeometry tablix:t itemRect:r point:NSMakePoint(110, 210) row:&row column:&column] ||
      row != 0 || column != 0)
    XCTFail(@"a point in the heading's first cell should hit it, not %lu, %lu", (unsigned long)row,
            (unsigned long)column);
  if (![RDLTablixGeometry tablix:t itemRect:r point:NSMakePoint(250, 245) row:&row column:&column] ||
      row != 1 || column != 1)
    XCTFail(@"a point in the second row's second cell should hit it, not %lu, %lu", (unsigned long)row,
            (unsigned long)column);
  if ([RDLTablixGeometry tablix:t itemRect:r point:NSMakePoint(10, 10) row:NULL column:NULL])
    XCTFail(@"%@", @"a point outside the item should not be a cell");

  // The last column's right edge belongs to the item's east resize handle.
  NSUInteger border = 99;
  if (![RDLTablixGeometry tablix:t itemRect:r columnBorderAtPoint:NSMakePoint(244, 210) column:&border] ||
      border != 0)
    XCTFail(@"%@", @"the border between the two columns belongs to the one on its left");
  if ([RDLTablixGeometry tablix:t itemRect:r columnBorderAtPoint:NSMakePoint(NSMaxX(r), 210) column:NULL])
    XCTFail(@"%@", @"the last column's right edge is the item's east handle, not a border");
  RDLTablix *one = [[RDLTablix alloc] init];
  one.columnSpecs = @[ RDLTestColumn(2.0, @"A", @"", nil, RDLTextAlignUnspecified, RDLTablixColumnKindText, nil) ];
  [one rebuildTablix];
  if ([RDLTablixGeometry tablix:one itemRect:r columnBorderAtPoint:NSMakePoint(244, 210) column:NULL])
    XCTFail(@"%@", @"a single-column tablix has no internal border");
  RDLTablix *grouped = [[RDLTablix alloc] init];
  grouped.name = @"Jobs";
  grouped.headerHeight = 0.5;
  grouped.rowHeight = 0.25;
  grouped.rowGroups = @[ @"Finish" ];
  grouped.columnSpecs = @[
    RDLTestColumn(2.0, @"Job", @"=Fields!Job.Value", nil, RDLTextAlignUnspecified, RDLTablixColumnKindText, nil),
    RDLTestColumn(1.0, @"Amount", @"=Fields!Amount.Value", nil, RDLTextAlignUnspecified, RDLTablixColumnKindText, nil),
  ];
  [grouped rebuildTablix];
  CGFloat header = [[grouped rowHeaderColumnWidths].firstObject doubleValue] * 72;
  NSRect g = NSMakeRect(100, 200, 6.0 * 72, 60);
  if ([RDLTablixGeometry tablix:grouped itemRect:g columnBorderAtPoint:NSMakePoint(100 + header, 210) column:NULL])
    XCTFail(@"%@", @"the edge of a row-header column is not a column border");
  CGFloat between = 100 + header + grouped.tablixBody.columns[0].width * 72;
  if (![RDLTablixGeometry tablix:grouped itemRect:g columnBorderAtPoint:NSMakePoint(between, 210) column:&border] ||
      border != 0)
    XCTFail(@"%@", @"the border after a grouped table's first body column is that column's");

  NSRect cell = [RDLTablixGeometry cellRectOf:t itemRect:r row:0 column:0];
  NSSize at200 = [RDLCanvasViewTransform(2.0) transformSize:cell.size];
  if (fabs(at200.width - 2 * NSWidth(cell)) > 0.01 || fabs(at200.height - 2 * NSHeight(cell)) > 0.01)
    XCTFail(@"%@", @"at 200% a cell should be drawn twice the size it is measured");
}

- (void)testHeaderCellsBelongToTheirMembers {
  RDLTablix *grouped = [[RDLTablix alloc] init];
  grouped.name = @"Jobs";
  grouped.headerHeight = 0.5;
  grouped.rowHeight = 0.25;
  grouped.rowGroups = @[ @"Finish" ];
  grouped.columnSpecs = @[
    RDLTestColumn(2.0, @"Job", @"=Fields!Job.Value", nil, RDLTextAlignUnspecified, RDLTablixColumnKindText, nil),
    RDLTestColumn(1.0, @"Amount", @"=Fields!Amount.Value", nil, RDLTextAlignUnspecified, RDLTablixColumnKindText, nil),
  ];
  [grouped rebuildTablix];
  RDLTablixMember *heading = grouped.rowHierarchy.members[0];
  RDLTablixMember *finish = grouped.rowHierarchy.members[1];
  RDLTablixMember *details = finish.members[0];
  RDLTablixMember *beside = [RDLTablixStructure addGroupWithExpression:@"=Fields!Job.Value"
                                                             placement:RDLGroupPlacementAfter
                                                              toMember:finish
                                                                  axis:RDLTablixAxisRows
                                                              inTablix:grouped
                                                                report:nil];
  if (beside == nil || [[grouped structuralProblems] count]) {
    XCTFail(@"the fixture should take a second group: %@", [grouped structuralProblems]);
    return;
  }
  NSUInteger finishRow = [RDLTablixGeometry gridRowOf:grouped
                                           forBodyRow:[grouped.rowHierarchy leafRangeOfMember:finish].location];
  NSUInteger besideRow = [RDLTablixGeometry gridRowOf:grouped
                                           forBodyRow:[grouped.rowHierarchy leafRangeOfMember:beside].location];
  if ([RDLTablixGeometry itemOf:grouped inRow:finishRow column:0] != finish.header.item ||
      [RDLTablixGeometry itemOf:grouped inRow:finishRow + 1 column:0] != nil ||
      [RDLTablixGeometry itemOf:grouped inRow:besideRow column:0] != beside.header.item)
    XCTFail(@"%@", @"each group's header should be drawn once, beside its own first row");
  RDLTablixCell *corner = [grouped.cornerRows.firstObject firstObject];
  if (corner.item == nil || [RDLTablixGeometry itemOf:grouped inRow:0 column:0] != corner.item)
    XCTFail(@"%@", @"beside the heading row, where no member has a header, the corner");
  NSArray<NSString *> *labels = [RDLTablixGeometry groupBracketLabelsOf:grouped axis:RDLTablixAxisRows];
  if (![labels isEqualToArray:@[ @"Finish / Job" ]] ||
      [[RDLTablixGeometry groupBracketLabelsOf:grouped axis:RDLTablixAxisColumns] count])
    XCTFail(@"the row brackets should name both groups side by side, and there should be no column bracket: %@", labels);

  NSUInteger bodyColumn = [RDLTablixGeometry gridColumnOf:grouped forBodyColumn:0];
  NSUInteger detailRow = [RDLTablixGeometry gridRowOf:grouped
                                           forBodyRow:[grouped.rowHierarchy leafRangeOfMember:details].location];
  if ([RDLTablixGeometry groupMemberOf:grouped gridRow:finishRow gridColumn:0 axis:RDLTablixAxisRows] != finish)
    XCTFail(@"%@", @"a group's header cell should name that group");
  if ([RDLTablixGeometry groupMemberOf:grouped gridRow:detailRow gridColumn:bodyColumn axis:RDLTablixAxisRows] != details)
    XCTFail(@"%@", @"a detail cell should name the details group around it");
  if ([RDLTablixGeometry groupMemberOf:grouped gridRow:0 gridColumn:bodyColumn axis:RDLTablixAxisRows] != heading)
    XCTFail(@"%@", @"a cell of the heading row, in no group, should name the heading's own member");
  if ([RDLTablixGeometry groupMemberOf:grouped gridRow:detailRow gridColumn:bodyColumn axis:RDLTablixAxisColumns] !=
          grouped.columnHierarchy.members[0] ||
      [RDLTablixGeometry groupMemberOf:grouped gridRow:detailRow gridColumn:0 axis:RDLTablixAxisColumns] != nil)
    XCTFail(@"%@", @"along the columns, a body cell names its column's member, and a row header none");
  RDLTablixMember *subtotal = finish.members[1];
  NSUInteger subtotalRow = [RDLTablixGeometry gridRowOf:grouped
                                             forBodyRow:[grouped.rowHierarchy leafRangeOfMember:subtotal].location];
  if ([RDLTablixGeometry groupMemberOf:grouped gridRow:subtotalRow gridColumn:bodyColumn axis:RDLTablixAxisRows] != finish)
    XCTFail(@"%@", @"a cell of a group's subtotal row should name the group around it");

  RDLTablixMember *amount = grouped.columnHierarchy.members[1];
  RDLTablixMember *across = [RDLTablixStructure addGroupWithExpression:@"=Fields!Finish.Value"
                                                             placement:RDLGroupPlacementParent
                                                              toMember:amount
                                                                  axis:RDLTablixAxisColumns
                                                              inTablix:grouped
                                                                report:nil];
  NSUInteger amountColumn = [RDLTablixGeometry gridColumnOf:grouped forBodyColumn:1];
  if (across == nil || [RDLTablixGeometry headerRowCountOf:grouped] != 1 ||
      [RDLTablixGeometry itemOf:grouped inRow:0 column:amountColumn] != across.header.item ||
      [RDLTablixGeometry itemOf:grouped inRow:0 column:amountColumn - 1] != nil)
    XCTFail(@"%@", @"a column group's header should be drawn over its own column, in the heading row");
  if (![[RDLTablixGeometry groupBracketLabelsOf:grouped axis:RDLTablixAxisColumns] isEqualToArray:@[ @"Finish" ]])
    XCTFail(@"%@", @"a column group should get a bracket of its own");
}


- (void)testSeveralItemsAreSelectedTogether {
  RDLReport *report = [RDLReport emptyReportNamed:@"Several"];
  NSMutableArray<RDLTextbox *> *boxes = [NSMutableArray array];
  for (NSUInteger i = 0; i < 3; i++) {
    RDLTextbox *box = [[RDLTextbox alloc] init];
    box.name = [NSString stringWithFormat:@"Box%lu", (unsigned long)i + 1];
    box.value = RDLV(box.name);
    box.left = 0.5;
    box.top = 0.5 + i * 0.75;
    box.width = 1.5;
    box.height = 0.4;
    [report.body.items addObject:box];
    [boxes addObject:box];
  }
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLCanvasView *canvas = [[RDLCanvasView alloc] initWithFrame:NSMakeRect(0, 0, 900, 900) context:ctx];
  NSPoint (^middleOf)(RDLItem *) = ^NSPoint(RDLItem *item) {
    NSRect r = NSZeroRect;
    [[canvas geometry] findRectOfItem:item rect:&r];
    return NSMakePoint(NSMidX(r) * ctx.zoom, NSMidY(r) * ctx.zoom);
  };
  NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 900, 900)
                                                 styleMask:NSTitledWindowMask
                                                   backing:NSBackingStoreBuffered
                                                     defer:YES];
  [[window contentView] addSubview:canvas];
  NSEvent *(^click)(NSPoint, NSEventType, NSUInteger) = ^NSEvent *(NSPoint p, NSEventType type, NSUInteger flags) {
    return [NSEvent mouseEventWithType:type
                              location:[canvas convertPoint:p toView:nil]
                         modifierFlags:flags
                             timestamp:0
                          windowNumber:[window windowNumber]
                               context:nil
                           eventNumber:0
                            clickCount:1
                              pressure:1];
  };

  [canvas mouseDown:click(middleOf(boxes[0]), NSEventTypeLeftMouseDown, 0)];
  [canvas mouseUp:click(middleOf(boxes[0]), NSEventTypeLeftMouseUp, 0)];
  if ([ctx.selection.items count] != 1 || [ctx selectedItem] != boxes[0])
    XCTFail(@"%@", @"a plain click should select just what it landed on");
  [canvas mouseDown:click(middleOf(boxes[1]), NSEventTypeLeftMouseDown, NSShiftKeyMask)];
  [canvas mouseUp:click(middleOf(boxes[1]), NSEventTypeLeftMouseUp, NSShiftKeyMask)];
  if ([ctx.selection.items count] != 2 || [ctx selectedItem] != boxes[0] ||
      ![ctx.selection isSelectedItem:boxes[1]])
    XCTFail(@"shift-clicking should add the second, keeping the first as the one shown: %@",
            [ctx.selection.items valueForKey:@"name"]);
  [canvas mouseDown:click(middleOf(boxes[1]), NSEventTypeLeftMouseDown, NSShiftKeyMask)];
  [canvas mouseUp:click(middleOf(boxes[1]), NSEventTypeLeftMouseUp, NSShiftKeyMask)];
  if ([ctx.selection.items count] != 1 || [ctx.selection isSelectedItem:boxes[1]])
    XCTFail(@"%@", @"shift-clicking it again should take it out");

  NSRect first = NSZeroRect, last = NSZeroRect;
  [[canvas geometry] findRectOfItem:boxes[0] rect:&first];
  [[canvas geometry] findRectOfItem:boxes[2] rect:&last];
  NSPoint from = NSMakePoint((NSMinX(first) - 6) * ctx.zoom, (NSMinY(first) - 6) * ctx.zoom);
  NSPoint to = NSMakePoint((NSMaxX(last) + 6) * ctx.zoom, (NSMaxY(last) + 6) * ctx.zoom);
  [canvas mouseDown:click(from, NSEventTypeLeftMouseDown, 0)];
  [canvas mouseDragged:click(to, NSEventTypeLeftMouseDragged, 0)];
  [canvas mouseUp:click(to, NSEventTypeLeftMouseUp, 0)];
  if ([ctx.selection.items count] != 3)
    XCTFail(@"the box should take hold of all three, took %@", [ctx.selection.items valueForKey:@"name"]);

  CGFloat wasTop = boxes[2].top;
  NSPoint grab = middleOf(boxes[1]);
  [canvas mouseDown:click(grab, NSEventTypeLeftMouseDown, 0)];
  [canvas mouseDragged:click(NSMakePoint(grab.x + 72, grab.y), NSEventTypeLeftMouseDragged, 0)];
  [canvas mouseUp:click(NSMakePoint(grab.x + 72, grab.y), NSEventTypeLeftMouseUp, 0)];
  if (fabs(boxes[0].left - 1.5) > 0.001 || fabs(boxes[2].left - 1.5) > 0.001 ||
      fabs(boxes[2].top - wasTop) > 0.001)
    XCTFail(@"all three should have moved an inch across: %g %g", boxes[0].left, boxes[2].left);
  [ctx.document.undoManager undo];
  if (fabs(boxes[0].left - 0.5) > 0.001 || fabs(boxes[2].left - 0.5) > 0.001)
    XCTFail(@"%@", @"one undo should put them all back");

  [ctx deleteSelectedItem];
  if ([report.body.items count] != 0)
    XCTFail(@"deleting should remove all three, %lu left", (unsigned long)[report.body.items count]);
  [ctx.document.undoManager undo];
  if ([report.body.items count] != 3)
    XCTFail(@"%@", @"one undo should bring all three back");
}


// Report Builder does not offer arranging commands over cell contents either.
- (void)testACellsContentsAreNotArrangedLikeItemsOnThePage {
  RDLReport *report = [RDLSamples atelierInvoice];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLCanvasView *canvas = [[RDLCanvasView alloc] initWithFrame:NSMakeRect(0, 0, 900, 900)
                                                       context:ctx];
  NSMenuItem *(^menuItem)(SEL) = ^NSMenuItem *(SEL action) {
    return [[NSMenuItem alloc] initWithTitle:@"x" action:action keyEquivalent:@""];
  };
  RDLTablix *region = nil;
  for (RDLItem *it in report.body.items)
    if ([it isKindOfClass:[RDLTablix class]])
      region = (RDLTablix *)it;
  RDLItem *inACell = region.tablixBody.rows[0].cells[0].item;
  RDLItem *inACellToo = region.tablixBody.rows[0].cells[1].item;
  if (inACell == nil || inACellToo == nil) {
    XCTFail(@"%@", @"the sample's table should have something in its first two cells");
    return;
  }
  [ctx.selection selectItems:@[ inACell, inACellToo ] inBandWithKey:@"body"];
  if ([canvas validateMenuItem:menuItem(@selector(makeSameSize:))] ||
      [canvas validateMenuItem:menuItem(@selector(alignLeftEdges:))])
    XCTFail(@"%@", @"a cell's contents are not arranged with these");
  CGFloat was = inACellToo.width;
  [canvas makeSameSize:nil];
  if (fabs(inACellToo.width - was) > 0.001)
    XCTFail(@"%@", @"and the command does nothing if it is reached another way");

  RDLImage *picture = [[RDLImage alloc] init];
  picture.name = @"Picture";
  picture.left = 4;
  picture.top = 5;
  picture.width = 1;
  picture.height = 1;
  [report.body.items addObject:picture];
  RDLTextbox *box = [[RDLTextbox alloc] init];
  box.name = @"Caption";
  box.left = 1;
  box.top = 5;
  box.width = 2;
  box.height = 0.4;
  [report.body.items addObject:box];
  [ctx.selection selectItems:@[ box, picture ] inBandWithKey:@"body"];
  if (![canvas validateMenuItem:menuItem(@selector(makeSameSize:))])
    XCTFail(@"%@", @"two things on the page can be sized alike, an image among them");
  [canvas makeSameSize:nil];
  if (fabs(picture.width - 2) > 0.001 || fabs(picture.height - 0.4) > 0.001)
    XCTFail(@"the image should take the first's size: %g x %g", picture.width, picture.height);
}

static CGFloat RDLDarkShareOfCode(NSString *source) {
  RDLReport *report = [RDLReport emptyReportNamed:@"Label"];
  RDLBarcode *code = [[RDLBarcode alloc] init];
  code.name = @"Code";
  code.symbology = RDLBarcodeSymbologyQRCode;
  code.value = [RDLValue valueWithSource:source];
  code.left = 0.5;
  code.top = 0.5;
  code.width = 2;
  code.height = 2;
  [report.body.items addObject:code];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  NSSize size = [RDLPageGeometry canvasSizeForReport:report zoom:1.0];
  RDLCanvasView *view = [[RDLCanvasView alloc] initWithFrame:NSMakeRect(0, 0, size.width, size.height) context:ctx];
  NSRect box = NSZeroRect;
  if (![[view geometry] findRectOfItem:code rect:&box])
    return -1;
  NSBitmapImageRep *rep = RDLRenderViewRegion(view, box);
  NSUInteger dark = 0, all = 0;
  for (NSInteger y = 0; y < [rep pixelsHigh]; y += 2)
    for (NSInteger x = 0; x < [rep pixelsWide]; x += 2, all++) {
      NSColor *c = [[rep colorAtX:x y:y] colorUsingColorSpaceName:NSDeviceRGBColorSpace];
      dark += [c redComponent] < 0.2 && [c greenComponent] < 0.2 && [c blueComponent] < 0.2;
    }
  return all ? (CGFloat)dark / all : 0;
}

// Text it will say is drawn as the code; an expression as a placeholder, since its source would scan as the wrong text.
- (void)testACodeIsDrawnOnTheCanvasOnlyForTextItWillSay {
  CGFloat literal = RDLDarkShareOfCode(@"HARBOR-0042");
  // About half of a QR code's modules are dark, and a third of the box is its quiet zone.
  XCTAssertTrue(literal > 0.2 && literal < 0.5, @"a literal's code: %.2f dark", literal);
  CGFloat expression = RDLDarkShareOfCode(@"=Parameters!Place.Value");
  XCTAssertTrue(expression >= 0 && expression < 0.05, @"an expression's placeholder: %.2f dark", expression);
}

- (void)testSelectedItemsAreAlignedSizedAndSpread {
  RDLReport *report = [RDLReport emptyReportNamed:@"Arranged"];
  NSMutableArray<RDLTextbox *> *boxes = [NSMutableArray array];
  CGFloat lefts[3] = {1.0, 2.0, 5.0};
  CGFloat tops[3] = {1.0, 1.5, 2.5};
  CGFloat widths[3] = {1.0, 0.5, 0.75};
  for (NSUInteger i = 0; i < 3; i++) {
    RDLTextbox *box = [[RDLTextbox alloc] init];
    box.name = [NSString stringWithFormat:@"Box%lu", (unsigned long)i + 1];
    box.left = lefts[i];
    box.top = tops[i];
    box.width = widths[i];
    box.height = 0.5;
    [report.body.items addObject:box];
    [boxes addObject:box];
  }
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLCanvasView *canvas = [[RDLCanvasView alloc] initWithFrame:NSMakeRect(0, 0, 900, 900) context:ctx];
  NSMenuItem *(^menuItem)(SEL) = ^NSMenuItem *(SEL action) {
    return [[NSMenuItem alloc] initWithTitle:@"x" action:action keyEquivalent:@""];
  };

  [ctx.selection selectItem:boxes[0] inBandWithKey:@"body"];
  if ([canvas validateMenuItem:menuItem(@selector(alignLeftEdges:))])
    XCTFail(@"%@", @"one item alone has nothing to line up with");

  [ctx.selection selectItems:boxes inBandWithKey:@"body"];
  if (![canvas validateMenuItem:menuItem(@selector(alignLeftEdges:))] ||
      ![canvas validateMenuItem:menuItem(@selector(distributeHorizontally:))])
    XCTFail(@"%@", @"three selected can be lined up and spread out");

  [canvas alignTopEdges:nil];
  if (fabs(boxes[1].top - 1.0) > 0.001 || fabs(boxes[2].top - 1.0) > 0.001 ||
      fabs(boxes[0].top - 1.0) > 0.001)
    XCTFail(@"all three should sit at the first's top: %g %g", boxes[1].top, boxes[2].top);
  [ctx.document.undoManager undo];
  if (fabs(boxes[2].top - 2.5) > 0.001)
    XCTFail(@"%@", @"one undo should put the tops back");

  [canvas makeSameWidth:nil];
  if (fabs(boxes[1].width - 1.0) > 0.001 || fabs(boxes[2].width - 1.0) > 0.001 ||
      fabs(boxes[2].height - 0.5) > 0.001)
    XCTFail(@"all three should take the first's width and keep their height: %g %g", boxes[1].width,
            boxes[2].width);

  [ctx.selection selectItems:boxes inBandWithKey:@"body"];
  [canvas distributeHorizontally:nil];
  CGFloat gapLeft = boxes[1].left - (boxes[0].left + boxes[0].width);
  CGFloat gapRight = boxes[2].left - (boxes[1].left + boxes[1].width);
  if (fabs(boxes[0].left - 1.0) > 0.001 || fabs(boxes[2].left - 5.0) > 0.001 ||
      fabs(gapLeft - gapRight) > 0.051)
    XCTFail(@"the gaps should match: %g and %g, ends at %g and %g", gapLeft, gapRight, boxes[0].left,
            boxes[2].left);
  [ctx.document.undoManager undo];
  if (fabs(boxes[1].left - 2.0) > 0.001)
    XCTFail(@"%@", @"one undo should put the middle one back");

  [ctx.selection selectItems:@[ boxes[2], boxes[0] ] inBandWithKey:@"body"];
  [canvas alignRightEdges:nil];
  if (fabs((boxes[0].left + boxes[0].width) - (boxes[2].left + boxes[2].width)) > 0.001)
    XCTFail(@"%@", @"the right edges should meet");
}


- (void)testAnItemIsResizedFromAnyOfItsEightHandles {
  if ([RDLHandleKinds() count] != 8)
    XCTFail(@"there should be eight grips, there are %lu", (unsigned long)[RDLHandleKinds() count]);
  NSRect box = NSMakeRect(2, 2, 4, 3);
  NSDictionary<NSString *, NSValue *> *middles = @{
    RDLHandleNorthWest : [NSValue valueWithPoint:NSMakePoint(2, 2)],
    RDLHandleNorth : [NSValue valueWithPoint:NSMakePoint(4, 2)],
    RDLHandleNorthEast : [NSValue valueWithPoint:NSMakePoint(6, 2)],
    RDLHandleWest : [NSValue valueWithPoint:NSMakePoint(2, 3.5)],
    RDLHandleEast : [NSValue valueWithPoint:NSMakePoint(6, 3.5)],
    RDLHandleSouthWest : [NSValue valueWithPoint:NSMakePoint(2, 5)],
    RDLHandleSouth : [NSValue valueWithPoint:NSMakePoint(4, 5)],
    RDLHandleSouthEast : [NSValue valueWithPoint:NSMakePoint(6, 5)],
  };
  for (NSString *kind in middles) {
    NSRect grip = RDLHandleRectOfKind(kind, box);
    NSPoint want = [middles[kind] pointValue];
    if (fabs(NSMidX(grip) - want.x) > 0.001 || fabs(NSMidY(grip) - want.y) > 0.001)
      XCTFail(@"the %@ grip should sit at %@, sits at %@", kind, NSStringFromPoint(want),
              NSStringFromPoint(NSMakePoint(NSMidX(grip), NSMidY(grip))));
  }
  NSRect nw = RDLRectResizedByHandle(box, RDLHandleNorthWest, NSMakeSize(-1, -1), 0.05);
  if (!NSEqualRects(nw, NSMakeRect(1, 1, 5, 4)))
    XCTFail(@"the north-west corner should give (1,1,5,4), gives %@", NSStringFromRect(nw));
  NSRect se = RDLRectResizedByHandle(box, RDLHandleSouthEast, NSMakeSize(1, 1), 0.05);
  if (!NSEqualRects(se, NSMakeRect(2, 2, 5, 4)))
    XCTFail(@"the south-east corner should give (2,2,5,4), gives %@", NSStringFromRect(se));
  NSRect west = RDLRectResizedByHandle(box, RDLHandleWest, NSMakeSize(1, 5), 0.05);
  if (!NSEqualRects(west, NSMakeRect(3, 2, 3, 3)))
    XCTFail(@"the west side should give (3,2,3,3), gives %@", NSStringFromRect(west));
  NSRect squashed = RDLRectResizedByHandle(box, RDLHandleNorthWest, NSMakeSize(99, 99), 0.05);
  if (NSWidth(squashed) <= 0 || NSHeight(squashed) <= 0 || NSMaxX(squashed) != NSMaxX(box))
    XCTFail(@"a squashed box should keep its far edges and a size: %@", NSStringFromRect(squashed));

  RDLReport *report = [RDLReport emptyReportNamed:@"Handles"];
  RDLTextbox *item = [[RDLTextbox alloc] init];
  item.name = @"Box";
  item.left = 1;
  item.top = 1;
  item.width = 2;
  item.height = 1;
  [report.body.items addObject:item];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLCanvasView *canvas = [[RDLCanvasView alloc] initWithFrame:NSMakeRect(0, 0, 900, 900) context:ctx];
  NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 900, 900)
                                                 styleMask:NSTitledWindowMask
                                                   backing:NSBackingStoreBuffered
                                                     defer:YES];
  [[window contentView] addSubview:canvas];
  [ctx.selection selectItem:item inBandWithKey:@"body"];
  NSRect rect = NSZeroRect;
  [[canvas geometry] findRectOfItem:item rect:&rect];
  NSEvent *(^at)(NSPoint, NSEventType) = ^NSEvent *(NSPoint p, NSEventType type) {
    return [NSEvent mouseEventWithType:type
                              location:[canvas convertPoint:NSMakePoint(p.x * ctx.zoom, p.y * ctx.zoom) toView:nil]
                         modifierFlags:0
                             timestamp:0
                          windowNumber:[window windowNumber]
                               context:nil
                           eventNumber:0
                            clickCount:1
                              pressure:1];
  };
  NSPoint corner = NSMakePoint(NSMinX(rect), NSMinY(rect));
  [canvas mouseDown:at(corner, NSEventTypeLeftMouseDown)];
  [canvas mouseDragged:at(NSMakePoint(corner.x - RDLPointsPerInch / 2, corner.y - RDLPointsPerInch / 2),
                         NSEventTypeLeftMouseDragged)];
  [canvas mouseUp:at(NSMakePoint(corner.x - RDLPointsPerInch / 2, corner.y - RDLPointsPerInch / 2),
                    NSEventTypeLeftMouseUp)];
  if (fabs(item.left - 0.5) > 0.001 || fabs(item.top - 0.5) > 0.001 || fabs(item.width - 2.5) > 0.001 ||
      fabs(item.height - 1.5) > 0.001)
    XCTFail(@"the corner drag should move and grow the box: %g %g %g %g", item.left, item.top,
            item.width, item.height);
  [ctx.document.undoManager undo];
  if (fabs(item.left - 1) > 0.001 || fabs(item.width - 2) > 0.001)
    XCTFail(@"%@", @"one undo should put the box back");
}


- (void)testDragsLineUpWithWhatIsNearThem {
  NSArray<NSValue *> *others = @[
    [NSValue valueWithRect:NSMakeRect(100, 100, 80, 40)],   // left 100, middle 140, right 180
    [NSValue valueWithRect:NSMakeRect(300, 400, 120, 60)],
  ];
  RDLSnapResult *left = RDLSnapMovedRect(NSMakeRect(103, 250, 50, 20), others, 5);
  if (!left.snapped || fabs(NSMinX(left.rect) - 100) > 0.001 || [left.guides count] != 1)
    XCTFail(@"the box should line up with the left edge, sits at %g with %lu lines",
            NSMinX(left.rect), (unsigned long)[left.guides count]);
  NSRect line = [[left.guides firstObject] rectValue];
  if (fabs(NSMinX(line) - 100) > 0.001 || NSHeight(line) < 100)
    XCTFail(@"the line should run down the edge they share: %@", NSStringFromRect(line));
  if (fabs(NSWidth(left.rect) - 50) > 0.001 || fabs(NSHeight(left.rect) - 20) > 0.001)
    XCTFail(@"%@", @"lining up should not resize the box");
  RDLSnapResult *middle = RDLSnapMovedRect(NSMakeRect(113, 250, 50, 20), others, 5);
  if (fabs(NSMidX(middle.rect) - 140) > 0.001)
    XCTFail(@"the middles should meet, sits at %g", NSMidX(middle.rect));
  RDLSnapResult *farAway = RDLSnapMovedRect(NSMakeRect(200, 250, 50, 20), others, 5);
  if (farAway.snapped || fabs(NSMinX(farAway.rect) - 200) > 0.001 || [farAway.guides count])
    XCTFail(@"%@", @"a box away from everything should be left where it is");
  RDLSnapResult *both = RDLSnapMovedRect(NSMakeRect(102, 98, 50, 20), others, 5);
  if (fabs(NSMinX(both.rect) - 100) > 0.001 || fabs(NSMinY(both.rect) - 100) > 0.001 ||
      [both.guides count] != 2)
    XCTFail(@"%@", @"a corner should line up both ways, with a line each");

  RDLSnapResult *edge = RDLSnapSizedRect(NSMakeRect(20, 100, 78, 40), RDLHandleEast, others, 5);
  if (fabs(NSMaxX(edge.rect) - 100) > 0.001 || fabs(NSMinX(edge.rect) - 20) > 0.001)
    XCTFail(@"the right edge should meet the box beside it: %@", NSStringFromRect(edge.rect));
  RDLSnapResult *size = RDLSnapSizedRect(NSMakeRect(500, 600, 82, 40), RDLHandleEast, others, 5);
  if (!size.snapped || fabs(NSWidth(size.rect) - 80) > 0.001 || fabs(NSMinX(size.rect) - 500) > 0.001)
    XCTFail(@"the box should take the neighbour's width: %@", NSStringFromRect(size.rect));
  RDLSnapResult *west = RDLSnapSizedRect(NSMakeRect(500, 600, 82, 40), RDLHandleWest, others, 5);
  if (fabs(NSWidth(west.rect) - 80) > 0.001 || fabs(NSMaxX(west.rect) - 582) > 0.001)
    XCTFail(@"a west drag should keep the right edge: %@", NSStringFromRect(west.rect));
}

- (void)testDraggingOnTheCanvasLinesUpWithNeighbours {
  RDLReport *report = [RDLReport emptyReportNamed:@"Guides"];
  RDLTextbox *fixed = [[RDLTextbox alloc] init];
  fixed.name = @"Fixed";
  fixed.left = 2;
  fixed.top = 1;
  fixed.width = 1;
  fixed.height = 0.5;
  RDLTextbox *moving = [[RDLTextbox alloc] init];
  moving.name = @"Moving";
  moving.left = 0.5;
  moving.top = 3;
  moving.width = 1;
  moving.height = 0.5;
  [report.body.items addObjectsFromArray:@[ fixed, moving ]];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLCanvasView *canvas = [[RDLCanvasView alloc] initWithFrame:NSMakeRect(0, 0, 1200, 1200) context:ctx];
  NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 1200, 1200)
                                                 styleMask:NSTitledWindowMask
                                                   backing:NSBackingStoreBuffered
                                                     defer:YES];
  [[window contentView] addSubview:canvas];
  NSEvent *(^at)(NSPoint, NSEventType) = ^NSEvent *(NSPoint p, NSEventType type) {
    return [NSEvent mouseEventWithType:type
                              location:[canvas convertPoint:NSMakePoint(p.x * ctx.zoom, p.y * ctx.zoom) toView:nil]
                         modifierFlags:0
                             timestamp:0
                          windowNumber:[window windowNumber]
                               context:nil
                           eventNumber:0
                            clickCount:1
                              pressure:1];
  };
  NSRect rect = NSZeroRect;
  [[canvas geometry] findRectOfItem:moving rect:&rect];
  NSPoint grab = NSMakePoint(NSMidX(rect), NSMidY(rect));
  // A hair short of lining the two up.
  CGFloat nearly = 1.47 * RDLPointsPerInch;
  [canvas mouseDown:at(grab, NSEventTypeLeftMouseDown)];
  [canvas mouseDragged:at(NSMakePoint(grab.x + nearly, grab.y), NSEventTypeLeftMouseDragged)];
  RDLCanvasInteraction *interaction = [canvas valueForKey:@"interaction"];
  if ([interaction.guides count] == 0)
    XCTFail(@"%@", @"a drag into line should show the line it met");
  if (fabs(moving.left - 2.0) > 0.001)
    XCTFail(@"the box should have taken the other's left edge, sits at %g", moving.left);
  [canvas mouseUp:at(NSMakePoint(grab.x + nearly, grab.y), NSEventTypeLeftMouseUp)];
  if ([interaction.guides count])
    XCTFail(@"%@", @"the lines should go when the mouse comes up");
}

static NSEvent *RDLKeyDownEvent(unichar c) {
  NSString *text = [NSString stringWithFormat:@"%C", c];
  return [NSEvent keyEventWithType:NSKeyDown
                          location:NSZeroPoint
                     modifierFlags:0
                         timestamp:0
                      windowNumber:0
                           context:nil
                        characters:text
       charactersIgnoringModifiers:text
                         isARepeat:NO
                           keyCode:0];
}

// The canvas once answered backspace but not forward delete.
- (void)testBothDeleteKeysDeleteWhatIsSelected {
  RDLReport *report = [RDLReport emptyReportNamed:@"Keys"];
  RDLTextbox * (^box)(NSString *, CGFloat) = ^RDLTextbox *(NSString *name, CGFloat top) {
    RDLTextbox *b = [[RDLTextbox alloc] init];
    b.name = name;
    b.value = RDLV(name);
    b.left = 1;
    b.top = top;
    b.width = 2;
    b.height = 0.3;
    [report.body.items addObject:b];
    return b;
  };
  RDLTextbox *first = box(@"First", 1);
  RDLTextbox *second = box(@"Second", 2);
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLCanvasView *canvas = [[RDLCanvasView alloc] initWithFrame:NSMakeRect(0, 0, 900, 1200)
                                                       context:ctx];
  [ctx.selection selectItem:first inBandWithKey:@"body"];
  [canvas keyDown:RDLKeyDownEvent(NSBackspaceCharacter)];
  if ([report.body.items containsObject:first])
    XCTFail(@"%@", @"backspace should delete what is selected");
  [ctx.selection selectItem:second inBandWithKey:@"body"];
  [canvas keyDown:RDLKeyDownEvent(NSDeleteFunctionKey)];
  if ([report.body.items containsObject:second])
    XCTFail(@"%@", @"the key marked Delete should delete it too");
  RDLTextbox *third = box(@"Third", 3);
  [ctx.selection selectItem:third inBandWithKey:@"body"];
  [canvas keyDown:RDLKeyDownEvent('x')];
  if (![report.body.items containsObject:third])
    XCTFail(@"%@", @"typing x is not deleting");
}

// Telling the panes on every repeat is slower than key repeat on GNUstep, so the burst arrived all at once.
- (void)testABurstOfNudgesTellsThePanesOnce {
  RDLReport *report = [RDLReport emptyReportNamed:@"Nudged"];
  RDLTextbox *box = [[RDLTextbox alloc] init];
  box.name = @"Box";
  box.left = 1;
  box.top = 1;
  box.width = 2;
  box.height = 0.5;
  [report.body.items addObject:box];
  RDLEditingContext *ctx = [[RDLEditingContext alloc] initWithReport:report];
  RDLCanvasView *canvas = [[RDLCanvasView alloc] initWithFrame:NSMakeRect(0, 0, 900, 900)
                                                       context:ctx];
  [ctx.selection selectItem:box inBandWithKey:@"body"];
  __block NSUInteger told = 0;
  id watcher = [[NSNotificationCenter defaultCenter]
      addObserverForName:RDLDocumentDidChangeNotification
                  object:ctx.document
                   queue:nil
              usingBlock:^(NSNotification *note) {
                RDL_UNUSED(note);
                told += 1;
              }];

  CGFloat was = box.left;
  for (NSUInteger i = 0; i < 6; i++)
    [canvas keyDown:RDLKeyDownEvent(NSRightArrowFunctionKey)];
  if (box.left <= was + 0.2)
    XCTFail(@"six presses should have moved it, it went from %g to %g", was, box.left);
  if (told != 0)
    XCTFail(@"the panes should not have been told yet, they were told %lu times",
            (unsigned long)told);

  [[canvas valueForKey:@"interaction"] performSelector:@selector(endNudge)];
  if (told != 1)
    XCTFail(@"letting go should tell them once, it told them %lu times", (unsigned long)told);
  [[ctx.document undoManager] undo];
  if (fabs(box.left - was) > 0.001)
    XCTFail(@"one undo should put it back where it started: %g against %g", box.left, was);
  [[NSNotificationCenter defaultCenter] removeObserver:watcher];
}

@end
